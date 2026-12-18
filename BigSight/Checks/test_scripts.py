"""Run the actual shell wrappers and scheduler against isolated fake tools."""
import fcntl
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


# The fake compiler installs this same program as the requested executable.
# Check lock ownership independently, including during signature verification.
TOOL = """#!/usr/bin/env python3
import fcntl, json, os, sys
from pathlib import Path

name = Path(sys.argv[0]).name
args = sys.argv[1:]
if name == "check":
    name = "render" if args else "keyboard"
with Path(os.environ["TEST_LOCK"]).open("r") as lock:
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        pass
    else:
        raise SystemExit("unscheduled command: " + name)
with open(os.environ["TEST_CALLS"], "a") as calls:
    print(json.dumps([name, *args]), file=calls)
if name == os.environ["FAIL_AT"]:
    print("FAIL", name)
    sys.exit(23)
if name == "swiftc":
    Path(args[args.index("-o")+1]).symlink_to(Path(__file__).absolute())
elif name == "keyboard":
    assert Path(sys.argv[0]).with_name("context.json").is_file()
    print("PASS keyboard")
elif name == "render":
    assert Path(args[0]).is_dir() and Path(args[1]).is_file() and args[2:] == ["render"]
    print("PASS render")
"""


class ScriptTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="Big Sight checks ")
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.checks = self.root / "BigSight/Checks"
        self.checks.mkdir(parents=True)
        for name in ("run.sh", "keyboard.sh", "release.sh", "milestone.sh", "schedule.py"):
            shutil.copy2(Path(__file__).with_name(name), self.checks / name)
        resources = self.root / "BigSight/Shared/Resources"
        resources.mkdir(parents=True)
        (resources / "context.json").write_text("{}")
        self.out = self.root / "Verification"
        self.out.mkdir()
        self.calls = self.root / "calls.jsonl"
        self.calls.touch()
        self.lock = self.root / "Library/Application Support/BigSight/heavy-phase.lock"
        self.lock.parent.mkdir(parents=True)
        self.bin = self.root / "bin"
        self.bin.mkdir()
        # Keep all real build executables off PATH, even if a mock is missing.
        for name in ("dirname", "mktemp", "rm", "rmdir", "cp", "mv", "cat", "mkdir", "sh"):
            (self.bin / name).symlink_to(shutil.which(name))
        (self.bin / "python3").symlink_to(sys.executable)
        for name in ("swiftc", "xcodebuild", "codesign"):
            script = self.bin / name
            script.write_text(TOOL)
            script.chmod(0o755)

    def invoke(self, script, *args, fail="", expected=0):
        env = dict(os.environ, HOME=str(self.root), PATH=str(self.bin), TMPDIR=str(self.root),
                   TEST_CALLS=str(self.calls), TEST_LOCK=str(self.lock), FAIL_AT=fail,
                   BIGSIGHT_MAX_WAIT="0", BIGSIGHT_LOCK_TIMEOUT="0")
        result = subprocess.run([self.checks / script, *args], cwd=self.root, env=env,
                                text=True, capture_output=True, timeout=20)
        self.assertEqual(result.returncode, expected, result.stderr + result.stdout)
        self.assertFalse(list(self.out.glob(".*.??????")))
        return result

    def commands(self):
        return [json.loads(line) for line in self.calls.read_text().splitlines()]

    def test_milestone_runs_in_order_and_signs_same_build(self):
        derived = self.root / "Derived Data"
        self.invoke("milestone.sh", derived)
        calls = self.commands()
        self.assertEqual([c[0] for c in calls],
                         ["swiftc", "keyboard", "swiftc", "render", "xcodebuild", "codesign"])
        self.assertEqual(calls[-2][-3:], ["-derivedDataPath", str(derived), "build"])
        self.assertEqual(calls[-1], ["codesign", "--verify", "--deep", "--strict",
                                     str(derived / "Build/Products/Release/Big Sight.app")])
        self.assertEqual((self.out / "keyboard.log").read_text(), "PASS keyboard\n")
        self.assertEqual((self.out / "routes.log").read_text(), "PASS render\n")

    def test_render_failure_publishes_diagnostic_and_status(self):
        log = self.out / "routes.log"
        log.write_text("earlier run")
        result = self.invoke("run.sh", fail="render", expected=23)
        self.assertEqual(result.stdout, "FAIL render\n")
        self.assertEqual(log.read_text(), result.stdout)

    def test_milestone_stops_on_keyboard_failure(self):
        log = self.out / "keyboard.log"
        log.write_text("earlier run")
        result = self.invoke("milestone.sh", fail="keyboard", expected=1)
        self.assertEqual(result.stdout, "FAIL keyboard\n")
        self.assertEqual(log.read_text(), "earlier run")
        self.assertEqual([c[0] for c in self.commands()], ["swiftc", "keyboard"])

    def test_tool_failures_stop_the_phase(self):
        for script, fail, names in [("keyboard.sh", "swiftc", ["swiftc"]),
                                    ("run.sh", "swiftc", ["swiftc"]),
                                    ("release.sh", "xcodebuild", ["xcodebuild"]),
                                    ("release.sh", "codesign", ["xcodebuild", "codesign"])]:
            with self.subTest(script=script, fail=fail):
                self.calls.write_text("")
                self.invoke(script, fail=fail, expected=23)
                self.assertEqual([c[0] for c in self.commands()], names)

    def test_timeout_preserves_logs_and_runs_no_commands(self):
        logs = [self.out / name for name in ("keyboard.log", "routes.log")]
        for log in logs:
            log.write_text("previous")
        with self.lock.open("w") as owner:
            fcntl.flock(owner, fcntl.LOCK_EX)
            for script in ("run.sh", "keyboard.sh", "release.sh", "milestone.sh"):
                with self.subTest(script=script):
                    result = self.invoke(script, expected=1 if script == "milestone.sh" else 75)
                    self.assertIn("held the lock", result.stderr)
                    self.assertEqual(self.commands(), [])
                    self.assertTrue(all(log.read_text() == "previous" for log in logs))


if __name__ == "__main__":
    unittest.main()
