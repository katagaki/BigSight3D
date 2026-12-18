"""Preview provenance and transactional publication, without launching Swift."""
import json
import os
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

from preview_manifest import MANIFEST, PENDING, publish, validate_views


class PreviewManifestTests(unittest.TestCase):
    def setUp(self):
        root = TemporaryDirectory()
        self.addCleanup(root.cleanup)
        self.directory = Path(root.name) / 'views'
        self.directory.mkdir()
        self.cameras = {'west': {'x': 8, 'y': 7.268}, 'east': {'x': 251}}
        self.scene = 'a'*64

    def send(self, frames, request=None):
        with TemporaryDirectory(dir=self.directory.parent) as tmp:
            staged = Path(tmp)
            for name, content in frames.items():
                (staged / (name + '.png')).write_bytes(content)
            publish(self.directory, staged, list(frames) if request is None else request,
                    self.scene, self.cameras)

    def validate(self, *names):
        return validate_views(self.directory, names)

    def test_immutable_legacy_directory_is_untouched(self):
        (self.directory / 'west.png').write_bytes(b'old')
        self.assertIsNone(self.validate('west'))
        self.assertFalse((self.directory / MANIFEST).exists())
        self.send({'east': b'new'})
        with self.assertRaisesRegex(ValueError, 'west'):
            self.validate('west')

    def test_disjoint_batches_and_pose_change(self):
        self.send({'west': b'west'})
        token = self.validate('west')
        self.cameras['west'] = {'y': 7.268, 'x': 8}
        self.send({'east': b'east'})
        self.assertEqual(self.validate('west'), token)
        self.assertEqual(self.validate('east', 'west'), self.validate('west', 'east'))
        self.cameras['west']['x'] += 1
        self.send({'east': b'east'})
        with self.assertRaisesRegex(ValueError, 'west'):
            self.validate('west', 'east')
        self.send({'west': b'west'})
        self.assertNotEqual(self.validate('west'), token)

    def test_scene_change_excludes_older_png_even_with_identical_pose(self):
        self.send({'east': b'east', 'west': b'west'})
        token = self.validate('east')
        self.scene = 'b'*64
        self.send({'east': b'east'})
        self.assertNotEqual(token, self.validate('east'))
        self.assertTrue((self.directory / 'west.png').is_file())
        with self.assertRaisesRegex(ValueError, 'west'):
            self.validate('east', 'west')

    def test_tampering_or_deletion_invalidates_only_requested_frame(self):
        self.send({'east': b'east', 'west': b'west'})
        token = self.validate('east')
        west = self.directory / 'west.png'
        west.write_bytes(b'fake')
        self.assertEqual(self.validate('east'), token)
        with self.assertRaisesRegex(ValueError, 'west.png'):
            self.validate('west')
        west.unlink()
        with self.assertRaisesRegex(ValueError, 'west.png'):
            self.validate('west')

    def test_missing_or_empty_frame_rejected_before_publishing(self):
        self.send({'west': b'old'})
        token = self.validate('west')
        for staged in ({'west': b'new'}, {'west': b'new', 'east': b''}):
            with self.assertRaisesRegex(RuntimeError, 'east.png'):
                self.send(staged, ['west', 'east'])
            self.assertEqual(self.validate('west'), token)
            self.assertFalse((self.directory / 'east.png').exists())

    def test_partial_publish_hidden_and_manifest_rename_rolls_back(self):
        self.send({'west': b'old'})
        token = self.validate('west')
        original = Path.replace
        def fail_manifest(src, dst):
            if dst == self.directory / MANIFEST:
                with self.assertRaisesRegex(ValueError, 'Incomplete'):
                    self.validate('west')
                raise OSError('injected rename failure')
            return original(src, dst)
        with patch.object(Path, 'replace', fail_manifest), self.assertRaisesRegex(OSError, 'injected'):
            self.send({'west': b'new', 'east': b'other'})
        self.assertEqual(self.validate('west'), token)
        self.assertFalse((self.directory / 'east.png').exists())

    def test_interrupted_request_requires_fresh_generation(self):
        self.send({'east': b'prior'})
        (self.directory / PENDING).touch()
        with self.assertRaisesRegex(ValueError, 'Incomplete'):
            self.validate('east')
        self.send({'west': b'fresh'})
        self.assertTrue(self.validate('west'))
        with self.assertRaisesRegex(ValueError, 'east'):
            self.validate('east')

    def test_hardlinked_snapshot_preserved_on_replacement(self):
        self.send({'west': b'old'})
        token = self.validate('west')
        snapshot = self.directory.parent / 'snapshot'
        snapshot.mkdir()
        for name in ('west.png', MANIFEST):
            os.link(self.directory / name, snapshot / name)
        self.send({'west': b'new'})
        self.assertNotEqual(self.validate('west'), token)
        self.assertEqual(validate_views(snapshot, ['west']), token)

    def test_invalid_metadata_never_falls_back_to_legacy(self):
        path = self.directory / MANIFEST
        for raw in ('{', '[]', '{}', json.dumps({'scene': self.scene, 'version': 1,
                                                  'frames': {'west': {'sha256': 'invalid'}}})):
            path.write_text(raw)
            with self.assertRaises(ValueError):
                self.validate('west')
        self.send({'east': b'fresh'})
        self.assertTrue(self.validate('east'))


if __name__ == '__main__':
    unittest.main()
