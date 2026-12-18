"""Exercise scene reuse and worker lifetime without launching SceneKit."""
from io import StringIO
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import Mock, patch

from preview_worker import Worker, scene_key


def process(*responses, startup=0):
    """Script the same line protocol emitted by Preview/main.swift."""
    ready = {"status": startup, "timings": {"world_s": 3.0}}
    lines = ["PREVIEW_READY " + json.dumps(ready)]
    for status, names in responses:
        result = {"status": status, "views": names, "timings": {"snapshot_s": 0.2}}
        lines.append("PREVIEW_RESULT " + json.dumps(result))
    return Mock(stdin=StringIO(), stdout=StringIO("\n".join(lines) + "\n"),
                poll=Mock(return_value=None))


class PreviewWorkerTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.context = self.root / "Shared/Resources/context.json"
        self.context.parent.mkdir(parents=True)
        self.context.write_text("{}")
        self.source = Path("Shared/World.swift")
        (self.root / self.source).write_text("struct World {}")
        self.binary = self.root / "preview"
        self.binary.write_bytes(b"binary")
        self.catalog = self.root / "poses.json"
        self.catalog.write_text("{}")
        self.worker = Worker()
        self.addCleanup(self.worker.close)

    def key(self):
        return scene_key(self.root, [self.source], self.binary)

    def render(self, name):
        return self.worker.render(self.key(), self.root, self.binary, self.root / "views",
                                  self.catalog, [name])

    def test_scene_key_tracks_content_and_source_names_but_not_poses(self):
        baseline = self.key()
        self.catalog.write_text('{"new": {}}')
        for path in (self.root / self.source, self.context, self.binary):
            with self.subTest(path=path.name):
                data = path.read_bytes()
                path.write_bytes(data)
                self.assertEqual(self.key(), baseline)
                path.write_bytes(data[:-1] + b"!")
                self.assertNotEqual(self.key(), baseline)
                path.write_bytes(data)
        other = Path("Shared/Renamed.swift")
        (self.root / other).write_bytes((self.root / self.source).read_bytes())
        self.assertNotEqual(scene_key(self.root, [other], self.binary), baseline)

    @patch("preview_worker.subprocess.Popen")
    def test_camera_changes_reuse_scene_and_forward_catalog(self, launch):
        child = launch.return_value = process((0, ["open"]), (0, ["covered"]))
        status, reused, phases = self.render("open")
        self.assertEqual((status, reused, phases["startup"]["world_s"]), (0, False, 3.0))
        other = self.root / "updated.json"
        other.write_text('{"covered": {}}')
        original = self.catalog
        self.catalog = other
        other_out = self.root / "staging"
        self.assertEqual(self.worker.render(self.key(), self.root, self.binary, other_out,
                                           self.catalog, ["covered"]),
                         (0, True, {"request": {"snapshot_s": 0.2}}))
        launch.assert_called_once()
        self.assertEqual(launch.call_args.args[0],
                         [self.binary, self.root / "views", original, "--worker"])
        self.assertEqual([json.loads(line) for line in child.stdin.getvalue().splitlines()],
                         [{"views": ["open"], "poses": str(original), "out": str(self.root/"views")},
                          {"views": ["covered"], "poses": str(other), "out": str(other_out)}])
        self.worker.close()
        self.worker.close()
        self.assertTrue(child.stdin.closed and child.stdout.closed)
        child.wait.assert_called_once()
        self.assertIsNone(self.worker.process)
        self.assertIsNone(self.worker.key)

    @patch("preview_worker.subprocess.Popen")
    def test_context_change_and_dead_worker_each_restart(self, launch):
        first, second, third = [process((0, ["gate"])) for _ in range(3)]
        launch.side_effect = [first, second, third]
        self.assertEqual(self.render("gate")[:2], (0, False))
        self.context.write_text('{"revision": 2}')
        self.assertEqual(self.render("gate")[:2], (0, False))
        self.assertTrue(first.stdin.closed and first.stdout.closed)
        second.poll.return_value = 1
        self.assertEqual(self.render("gate")[:2], (0, False))
        self.assertTrue(second.stdin.closed and second.stdout.closed)
        self.assertEqual(launch.call_count, 3)

    @patch("preview_worker.subprocess.Popen")
    def test_failed_startup_failed_frame_and_wrong_reply_drop_process(self, launch):
        for child in (process(startup=1), process((1, ["gate"])), process((0, ["wrong"]))):
            with self.subTest(child=child), patch("builtins.print"):
                launch.return_value = child
                self.assertEqual(self.render("gate")[:2], (1, False))
                self.assertTrue(child.stdin.closed and child.stdout.closed)
                self.assertIsNone(self.worker.process)
                self.assertIsNone(self.worker.key)

    @patch("preview_worker.subprocess.Popen")
    def test_broken_protocol_discards_worker(self, launch):
        for reply in ("", "PREVIEW_RESULT {\n", "PREVIEW_RESULT []\n", "PREVIEW_RESULT {}\n"):
            with self.subTest(reply=reply):
                child = process()
                child.stdout = StringIO(child.stdout.getvalue()+reply)
                launch.return_value = child
                with self.assertRaises(RuntimeError):
                    self.render("gate")
                self.assertTrue(child.stdin.closed and child.stdout.closed)
                self.assertIsNone(self.worker.process)
                self.assertIsNone(self.worker.key)
        launch.return_value = process((0, ["gate"]))
        self.assertEqual(self.render("gate")[:2], (0, False))

    @patch("preview_worker.subprocess.Popen")
    def test_shutdown_timeout_terminates_and_reaps(self, launch):
        child = launch.return_value = process((0, ["gate"]))
        child.wait.side_effect = [subprocess.TimeoutExpired("preview", 10),
                                  subprocess.TimeoutExpired("preview", 5), 0]
        self.render("gate")
        self.worker.close()
        child.terminate.assert_called_once()
        child.kill.assert_called_once()
        self.assertEqual(child.wait.call_count, 3)
        self.assertTrue(child.stdin.closed and child.stdout.closed)


if __name__ == "__main__":
    unittest.main()
