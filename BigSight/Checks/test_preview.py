"""Exercise a concurrent save during preview selection without invoking Swift."""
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
                return subprocess.CompletedProcess(command, 0)

            def run():
                context = {"__file__": str(script)}
                with patch.object(sys, "argv", args), patch("subprocess.run", fake):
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

            def update(path):
                nonlocal saved
                if str(path) == "Shared/EntranceDetails.swift" and not saved:
                    south.write_text(south.read_text()+"\n")
                    saved = True
                return original(path)

            with patch.object(Path, "read_bytes", update):
                run()
            self.assertTrue(saved)
            self.assertIn("tower-elevation", calls[-1])
            self.assertIn("garage-photo", calls[-1])
            self.assertNotIn("east-truss", calls[-1])
            history = json.loads((cache/"affected.json").read_text())
            self.assertEqual(history["Shared/SouthDetails.swift"], south.stat().st_mtime_ns)


if __name__ == "__main__":
    unittest.main()
