"""Run scheduler tests without invoking Swift or touching a real job lock."""
import os
from pathlib import Path
import select
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

import schedule


class ScheduleTests(unittest.TestCase):
    def setUp(self):
        home = tempfile.TemporaryDirectory()
        self.addCleanup(home.cleanup)
        self.home = Path(home.name)
        env = patch.dict(os.environ, HOME=home.name, BIGSIGHT_MAX_WAIT="0",
                         BIGSIGHT_LOCK_TIMEOUT="0", BIGSIGHT_PHASE_FD="999999")
        env.start()
        self.addCleanup(env.stop)
        self.cli = [sys.executable, str(Path(schedule.__file__).resolve()), "--phase", "test", "--"]

    def invoke(self, *args, **kwargs):
        return subprocess.run(self.cli + list(args), text=True, capture_output=True,
                              timeout=10, cwd=self.home, **kwargs)

    def test_different_working_directory_excludes_writer_then_releases(self):
        with self.assertRaisesRegex(RuntimeError, "failed"):
            with schedule.heavy_phase("build") as fd:
                with schedule.heavy_phase("nested") as other:
                    self.assertEqual(fd, other)
                result = self.invoke("/bin/echo", "unsafe")
                self.assertEqual(result.returncode, 75, result.stderr)
                self.assertEqual(result.stdout, "")
                raise RuntimeError("failed")
        result = self.invoke("/bin/echo", "ok")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, "ok\n")
        self.assertIn("load1=", result.stderr)

    def test_cli_exec_retains_lock_and_status(self):
        with schedule.heavy_phase("parent") as fd:
            result = self.invoke("/bin/echo", "nested", **schedule.nested_job(fd))
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stdout, "nested\n")
            self.assertNotIn("load1=", result.stderr)
        result = self.invoke(*self.cli, "/bin/sh", "-c", "exit 17")
        self.assertEqual(result.returncode, 17, result.stderr)
        self.assertEqual(result.stderr.count("load1="), 1)
        # Deliberately drop the inherited descriptor to simulate an unrelated job.
        result = self.invoke(sys.executable, "-c",
                             "import subprocess,sys; sys.exit(subprocess.call(sys.argv[1:]))",
                             *self.cli, "/bin/echo", "unsafe")
        self.assertEqual(result.returncode, 75, result.stderr)
        self.assertEqual(result.stdout, "")

    def test_concurrent_cli_payloads_do_not_overlap(self):
        # Hold the first payload open until the contender reports its state.
        # Python 3.9 on macOS gives time.monotonic() a per-process epoch.
        payload = """
import sys, time
clock = lambda: time.clock_gettime(time.CLOCK_MONOTONIC)
print(clock(), flush=True)
if sys.argv[1] == 'first':
    sys.stdin.readline()
print(clock(), flush=True)
"""
        def launch(name):
            proc = subprocess.Popen(self.cli + [sys.executable, "-c", payload, name],
                                    cwd=self.home, text=True, stdin=subprocess.PIPE,
                                    stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                    env=dict(os.environ, BIGSIGHT_LOCK_TIMEOUT="5"))
            def cleanup():
                if proc.poll() is None:
                    proc.kill()
                proc.communicate()
            self.addCleanup(cleanup)
            return proc

        def line(stream):
            self.assertTrue(select.select([stream], [], [], 10)[0], "scheduler stalled")
            return stream.readline()

        first = launch("first")
        start = float(line(first.stdout))
        second = launch("second")
        self.assertIn("queued", line(second.stderr))
        third = launch("third")
        self.assertIn("queued", line(third.stderr))
        out, err = first.communicate(input="release\n", timeout=10)
        self.assertEqual(first.returncode, 0, err)
        end = float(out)
        out, err = second.communicate(timeout=10)
        self.assertEqual(second.returncode, 0, err)
        second_start, second_end = map(float, out.split())
        self.assertLess(start, end)
        self.assertLessEqual(end, second_start)
        self.assertLessEqual(second_start, second_end)
        out, err = third.communicate(timeout=10)
        self.assertEqual(third.returncode, 0, err)
        self.assertLessEqual(second_end, float(out.split()[0]))

    def test_delay_budget_and_early_recovery(self):
        for observations, total in [([True, True, True], 2.5), ([True, False], 1), ([False], 0)]:
            elapsed = 0.0
            def advance(seconds):
                nonlocal elapsed
                elapsed += seconds
            logs = []
            with patch.object(schedule.time, "monotonic", lambda: elapsed), \
                 patch.object(schedule.time, "sleep", advance), \
                 patch.object(schedule, "_sample", side_effect=[(v, "sample") for v in observations]):
                schedule._wait_for_headroom(2.5, logs.append)
            self.assertEqual(elapsed, total)
            self.assertEqual(len(logs), len(observations))

    def test_cpu_memory_and_load_fallback(self):
        for idle, pressure, expected in [(95, 1, False), (5, 1, True), (95, 2, True)]:
            with patch.object(schedule, "_ticks", side_effect=[(0,0,0,0),(100-idle,0,idle,0)]), \
                 patch.object(schedule, "_pressure", return_value=pressure), \
                 patch.object(schedule.time, "sleep"), patch.object(os, "getloadavg", return_value=(99,0,0)):
                self.assertEqual(schedule._sample(1)[0], expected)
        with patch.object(os, "getloadavg", return_value=(99,0,0)), patch.object(os, "cpu_count", return_value=4), \
             patch.object(schedule, "_ticks", side_effect=OSError), patch.object(schedule, "_pressure", side_effect=OSError):
            self.assertTrue(schedule._sample(1)[0])

    def test_invalid_delays_and_lock_symlink(self):
        for limit in ("-1", "inf", "nan", "no"):
            with self.assertRaises(ValueError), schedule.heavy_phase("test", max_wait=limit):
                self.fail("invalid delay ran a job")
        directory = self.home / "Library/Application Support/BigSight"
        directory.mkdir(parents=True, exist_ok=True)
        target = self.home / "other"
        (directory / "heavy-phase.lock").symlink_to(target)
        with self.assertRaises(OSError), schedule.heavy_phase("test"):
            self.fail("lock followed symlink")
        self.assertFalse(target.exists())


if __name__ == "__main__":
    unittest.main()
