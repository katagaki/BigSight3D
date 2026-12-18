"""Exercise a concurrent save during preview selection without invoking Swift."""
from contextlib import redirect_stdout
import fcntl
from io import StringIO
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
from unittest.mock import patch
import unittest


class PreviewTest(unittest.TestCase):
    def test_save_during_snapshot(self):
        root = Path(__file__).resolve().parents[1]
        with tempfile.TemporaryDirectory() as tmp:
            project = Path(tmp)
            for folder in ("Shared", "Checks/Preview"):
                shutil.copytree(root/folder, project/folder)
            script = project/"Checks/preview.py"
            shutil.copy2(root/"Checks/preview.py", script)
            cache = project/"cache"
            args = [str(script), "--cache", str(cache), "--affected"]
            calls = []

            def fake(command, **kwargs):
                calls.append(command)
                if command[0] != "swiftc":
                    for view in command[3:]:
                        (command[1]/(view+".png")).write_bytes(b"frame")
                return subprocess.CompletedProcess(command, 0)

            def run():
                context = {"__file__": str(script)}
                with patch.object(sys, "argv", args), patch("subprocess.run", fake), \
                        patch.dict(os.environ, HOME=tmp, BIGSIGHT_MAX_WAIT="0", BIGSIGHT_LOCK_TIMEOUT="0"):
                    try:
                        with self.assertRaises(SystemExit) as done:
                            exec(compile(script.read_text(), str(script), "exec"), context)
                        self.assertEqual(done.exception.code, 0)
                    finally:
                        context["lock"].close()
                        os.chdir(root_before_test)

            root_before_test = Path.cwd()
            run()
            entry = project/"Shared/EntranceDetails.swift"
            entry.write_text(entry.read_text()+"\n")
            south = project/"Shared/SouthDetails.swift"
            original = Path.read_bytes
            saved = False
            reads = 0

            def update(path):
                nonlocal saved, reads
                if str(path) == "Shared/EntranceDetails.swift":
                    reads += 1
                # Save after copying, during the verification pass.
                if reads == 3 and not saved:
                    south.write_text(south.read_text()+"\n")
                    saved = True
                return original(path)

            with patch.object(Path, "read_bytes", update):
                run()
            self.assertTrue(saved)
            self.assertGreaterEqual(reads, 5)
            self.assertIn("tower-elevation", calls[-1])
            self.assertIn("garage-photo", calls[-1])
            self.assertNotIn("east-truss", calls[-1])
            history = json.loads((cache/"affected.json").read_text())
            self.assertEqual(history["Shared/SouthDetails.swift"], hashlib.sha256(south.read_bytes()).hexdigest())


class BatchTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.addCleanup(os.chdir, Path.cwd())
        root = Path(tmp.name).resolve()
        self.script = root/"Checks/preview.py"
        (root/"Checks/Preview").mkdir(parents=True)
        (root/"Shared/Resources").mkdir(parents=True)
        (root/"Shared/Resources/context.json").write_text("{}")
        (root/"Checks/Preview/main.swift").write_text("// fake")
        (root/"Checks/Preview/seed.json").write_text('{"a":{},"b":{},"c":{}}')
        self.cache = root/"cache"
        self.frames = self.cache/"views"
        self.frames.mkdir(parents=True)
        (self.frames/"a.png").write_bytes(b"previous")
        self.source = Path(__file__).with_name("preview.py").read_text()

    def batch(self, lines, command, cold=True, catalog=None):
        argv = [str(self.script), "--batch", "--cache", str(self.cache)]
        if cold:
            argv.append("--cold")
        if catalog:
            argv.extend(["--catalog", str(catalog)])
        output = StringIO()
        with patch.object(sys, "argv", argv), patch.object(sys, "stdin", StringIO(lines)), \
                patch("subprocess.run", command), redirect_stdout(output), \
                patch.dict(os.environ, HOME=str(self.cache), BIGSIGHT_MAX_WAIT="0", BIGSIGHT_LOCK_TIMEOUT="0"):
            with self.assertRaises(SystemExit) as done:
                exec(compile(self.source, str(self.script), "exec"), {"__file__": str(self.script)})
        reports = [json.loads(line.split(" ",1)[1]) for line in output.getvalue().splitlines()
                   if line.startswith("PREVIEW_BATCH ")]
        self.assertEqual(len(reports), len(lines.splitlines()))
        self.assertFalse(list(self.cache.glob("request-*")))
        return done.exception.code, reports

    def test_two_matching_live_stamps_cannot_hide_an_intervening_edit(self):
        # The old stamp-copy-stamp sequence accepted A, B, A and built B.
        script = Path("Checks/Preview/main.swift")
        original = Path.read_bytes
        reads = []
        def read(path):
            if path == script:
                data = b"// interim" if len(reads) == 1 else original(path)
                reads.append(data)
                return data
            return original(path)
        def run(cmd, **kwargs):
            if cmd[0] == "swiftc":
                self.assertEqual((kwargs["cwd"]/script).read_bytes(), b"// fake")
            else:
                (cmd[1]/"a.png").write_bytes(b"new")
            return subprocess.CompletedProcess(cmd, 0)
        with patch.object(Path, "read_bytes", read):
            status, _ = self.batch('["a"]\n', run)
        self.assertEqual(status, 0)
        self.assertEqual(reads[:3], [b"// fake", b"// interim", b"// fake"])

    def test_save_revert_during_capture(self):
        # First request primes the snapshot. The second sees a transient
        # version of the source and catalog, then both revert before the
        # verification pass. Neither transient copy may reach the worker.
        script = Path("Checks/Preview/main.swift")
        catalog = self.script.parent / "Preview/seed.json"
        original = Path.read_bytes
        builds = 0
        transient = set()
        def read(path):
            if builds == 1 and path in (script, catalog) and path not in transient:
                transient.add(path)
                return b"// interim" if path == script else b'{"a":'
            return original(path)
        def run(cmd, **kwargs):
            nonlocal builds
            if cmd[0] == "swiftc":
                builds += 1
                self.assertEqual((kwargs["cwd"]/script).read_bytes(), b"// fake")
            else:
                self.assertEqual(json.loads(cmd[2].read_text()), {"a": {}, "b": {}, "c": {}})
                (cmd[1]/"a.png").write_bytes(b"new")
            return subprocess.CompletedProcess(cmd, 0)
        with patch.object(Path, "read_bytes", read):
            status, reports = self.batch('["a"]\n["a"]\n', run, catalog=catalog)
        self.assertEqual(status, 0)
        self.assertEqual(transient, {script, catalog})
        self.assertEqual(builds, 2)
        self.assertEqual(reports[0]["scene_sha256"], reports[1]["scene_sha256"])
        self.assertEqual(reports[1]["catalog_sha256"], hashlib.sha256(catalog.read_bytes()).hexdigest())

    def test_report_hashes_copied_bytes_even_if_live_source_changes_during_compile(self):
        paths = ["Shared/A.swift", "Shared/B.swift", "Checks/Preview/main.swift",
                 "Shared/Resources/context.json"]
        root = self.script.parents[1]
        for name in paths[:2]:
            (root/name).write_text(name)
        expected = hashlib.sha256()
        for name in paths:
            expected.update(name.encode() + b"\0")
            expected.update(hashlib.sha256((root/name).read_bytes()).digest())
        def run(cmd, **kwargs):
            if cmd[0] == "swiftc":
                (root/paths[0]).write_text("new editor contents")
            else:
                (cmd[1]/"a.png").write_bytes(b"new")
            return subprocess.CompletedProcess(cmd, 0)
        status, reports = self.batch('["a"]\n', run)
        self.assertEqual(status, 0)
        self.assertEqual(reports[0]["scene_sha256"], expected.hexdigest())
        self.assertEqual((self.cache/"snapshot"/paths[0]).read_text(), paths[0])

    def test_synchronous_child_retains_phase_after_controller_exit(self):
        # Simulate an interrupted controller by letting one child outlive
        # the phase. Check the real lock after the parent's fd is closed.
        lock = self.cache/"Library/Application Support/BigSight/heavy-phase.lock"
        for phase in ("compiler", "cold renderer"):
            with self.subTest(phase=phase):
                child = None
                def fake(cmd, **kwargs):
                    nonlocal child
                    build = cmd[0] == "swiftc"
                    if build == (phase == "compiler"):
                        kwargs.pop("check", None)
                        child = subprocess.Popen([sys.executable, "-c", "import sys; sys.stdin.read()"],
                                                 stdin=subprocess.PIPE, **kwargs)
                    if not build:
                        (cmd[1]/"a.png").write_bytes(b"frame")
                    return subprocess.CompletedProcess(cmd,0)
                try:
                    status, _ = self.batch('["a"]\n', fake)
                    self.assertEqual(status,0)
                    self.assertIsNotNone(child)
                    with lock.open("r") as probe, self.assertRaises(BlockingIOError):
                        fcntl.flock(probe, fcntl.LOCK_EX | fcntl.LOCK_NB)
                finally:
                    if child is not None:
                        child.communicate(timeout=10)
                with lock.open("r") as probe:
                    fcntl.flock(probe, fcntl.LOCK_EX | fcntl.LOCK_NB)

    def test_failures_do_not_abort_or_publish_partial_batches(self):
        attempts = iter(["compiler", "failed", "missing", "ok"])
        def fake(cmd, **kwargs):
            if cmd[0] == "swiftc":
                self.attempt = next(attempts)
                if self.attempt == "compiler":
                    raise subprocess.CalledProcessError(2, cmd)
            else:
                for name in cmd[3:]:
                    if self.attempt != "missing" or name == "a":
                        (cmd[1]/(name+".png")).write_bytes(b"new")
            return subprocess.CompletedProcess(cmd, int(self.attempt == "failed"))
        lines = '{\n{}\n["unknown"]\n["a"]\n["a"]\n["a","b"]\n["c"]\n'
        status, reports = self.batch(lines, fake)
        self.assertNotEqual(status, 0)
        self.assertEqual([r["status"] for r in reports], [1,1,1,2,1,1,0])
        self.assertTrue(all(not r["published"] for r in reports[:-1]))
        self.assertEqual(reports[-1]["published"], ["c"])
        self.assertEqual((self.frames/"a.png").read_bytes(), b"previous")
        self.assertFalse((self.frames/"b.png").exists())
        self.assertEqual((self.frames/"c.png").read_bytes(), b"new")

    def test_rollback_on_rename_failure(self):
        def fake(cmd, **kwargs):
            if cmd[0] != "swiftc":
                for name in cmd[3:]:
                    (cmd[1]/(name+".png")).write_bytes(b"new")
            return subprocess.CompletedProcess(cmd,0)
        replace = Path.replace
        def fail(path, dest):
            if dest == self.frames/"c.png":
                raise OSError("rename failure")
            return replace(path,dest)
        with patch.object(Path,"replace",fail):
            status,reports = self.batch('["a","b","c"]\n',fake)
        self.assertNotEqual(status,0)
        self.assertIn("rename failure",reports[0]["error"])
        self.assertEqual((self.frames/"a.png").read_bytes(), b"previous")
        self.assertFalse((self.frames/"b.png").exists())

    def test_cold_timings_persist_in_batch(self):
        def run(cmd, **kwargs):
            if cmd[0] == "swiftc":
                return subprocess.CompletedProcess(cmd,0)
            (cmd[1]/"a.png").write_bytes(b"new")
            log = 'PASS Frame a\nPreview timings {"timings":{"world_s":1.3,"scene_s":20}}\n'
            return subprocess.CompletedProcess(cmd,0,stdout=log)
        status,reports = self.batch('["a"]\n',run)
        self.assertEqual(status,0)
        self.assertEqual(reports[0]["phases"]["cold"],dict(world_s=1.3,scene_s=20))

    def test_warm_worker_reports_keep_benchmark_fields(self):
        def build(cmd, **kwargs):
            self.assertEqual(cmd[0],"swiftc")
            cmd[-1].write_bytes(b"program")
        stages = []
        def render(key, root, binary, frames, catalog, views):
            stages.append(frames)
            (frames/"a.png").write_bytes(str(len(stages)).encode())
            return 0,len(stages)>1,{}
        with patch("preview_worker.Worker.render", side_effect=render):
            status,reports = self.batch('["a"]\n["a"]\n',build,cold=False)
        self.assertEqual(status,0)
        self.assertNotEqual(stages[0],stages[1])
        for i,report in enumerate(reports):
            self.assertEqual(report["scene_reused"],i==1)
            self.assertEqual(report["views"],["a"])
            self.assertEqual(report["directory"],str(self.frames.resolve()))
            self.assertGreaterEqual(report["total_s"],0)
        self.assertEqual((self.frames/"a.png").read_bytes(),b"2")


if __name__ == "__main__":
    unittest.main()
