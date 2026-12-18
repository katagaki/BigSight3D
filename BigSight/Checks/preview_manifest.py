"""Provenance for a shared preview directory. Writers hold preview.py's cache lock."""
import hashlib
import json
import os
from pathlib import Path
import re


MANIFEST = 'preview-manifest.json'
PENDING = '.preview-publishing'
HEX = re.compile('[a-f0-9]{64}')


def digest(value):
    data = json.dumps(value, sort_keys=True, separators=(',', ':'), allow_nan=False)
    return hashlib.sha256(data.encode()).hexdigest()


def _frame_hash(path):
    with path.open('rb') as source:
        h = hashlib.sha256()
        for chunk in iter(lambda: source.read(1024*1024), b''):
            h.update(chunk)
        return h.hexdigest()


def _read(directory):
    path = directory / MANIFEST
    try:
        raw = path.read_text()
    except FileNotFoundError:
        return None
    data = json.loads(raw)
    if not (isinstance(data, dict) and type(data.get('version')) is int and data['version'] == 1
            and isinstance(data.get('frames'), dict)
            and isinstance(data.get('scene'), str) and HEX.fullmatch(data['scene'])):
        raise ValueError(f'Invalid preview manifest in {directory}')
    for name, record in data['frames'].items():
        if '/' in name or '\0' in name or not (isinstance(record, dict) and all(
                isinstance(record.get(key), str) and HEX.fullmatch(record[key])
                for key in ('pose', 'sha256'))):
            raise ValueError(f'Invalid preview record for {name} in {directory}')
    return data


def reusable_views(directory, views, scene, cameras):
    """Called under the writer lock. Treat damaged records as cache misses."""
    if (directory / PENDING).exists():
        return set()
    try:
        data = _read(directory)
    except (ValueError, OSError):
        return set()
    if not data or data['scene'] != scene:
        return set()
    hits = set()
    for name in set(views):
        record = data['frames'].get(name)
        if not record or record['pose'] != digest(cameras[name]):
            continue
        path = directory / (name + '.png')
        try:
            if path.is_file() and _frame_hash(path) == record['sha256']:
                hits.add(name)
        except OSError:
            continue
    return hits


def validate_views(directory, views):
    """Return a token for the requested cameras, or None for legacy snapshots.

    Compare tokens before and after an analysis to reject a concurrent change.
    Publishing an unrelated view of the same scene does not change this token.
    """
    directory = Path(directory)
    if (directory / PENDING).exists():
        raise ValueError(f'Incomplete preview publication in {directory}')
    data = _read(directory)
    if data is None:
        return None
    selected = {}
    for name in sorted(set(views)):
        record = data['frames'].get(name)
        if record is None:
            raise ValueError(f'Stale or missing preview camera {name} in {directory}')
        path = directory / (name + '.png')
        if not path.is_file() or _frame_hash(path) != record['sha256']:
            raise ValueError(f'Missing or changed preview frame {path}')
        selected[name] = record
    if (directory / PENDING).exists():
        raise ValueError(f'Incomplete preview publication in {directory}')
    return digest([data['scene'], selected])


def publish(directory, staged, views, scene, cameras):
    """Publish one complete request, retaining prior views only for unchanged poses.

    The pending marker also protects the first publication in a legacy directory.
    A crash leaves it in place until a fresh request establishes a new generation.
    """
    if not HEX.fullmatch(scene):
        raise ValueError('Invalid preview scene digest')
    pending = directory / PENDING
    interrupted = pending.exists()
    try:
        old = None if interrupted else _read(directory)
    except ValueError:
        # A new complete request can repair a corrupt cache. Never reuse it.
        old = None
    records = {}
    if old and old['scene'] == scene:
        records = {name: prior for name, prior in old['frames'].items()
                   if name in cameras and prior['pose'] == digest(cameras[name])}
    outputs = []
    for name in dict.fromkeys(views):
        if '/' in name or '\0' in name or name not in cameras:
            raise ValueError(f'Invalid preview camera {name!r}')
        filename = name + '.png'
        source = staged / filename
        if not source.is_file() or not source.stat().st_size:
            raise RuntimeError('Missing preview frame ' + filename)
        records[name] = {'pose': digest(cameras[name]), 'sha256': _frame_hash(source)}
        outputs.append(filename)
    data = {'version': 1, 'scene': scene, 'frames': records}
    (staged / MANIFEST).write_text(json.dumps(data, sort_keys=True) + '\n')
    outputs.append(MANIFEST)

    # Replace the manifest last. Preserve existing inodes, including hard links
    # held by immutable snapshots. Only a complete rollback clears the marker.
    backup = staged / 'previous'
    backup.mkdir()
    for filename in outputs:
        if (directory / filename).exists():
            os.link(directory / filename, backup / filename)
    published = []
    pending.touch()
    try:
        for filename in outputs:
            (staged / filename).replace(directory / filename)
            published.append(filename)
        pending.unlink()
    except OSError:
        for filename in reversed(published):
            if (backup / filename).exists():
                (backup / filename).replace(directory / filename)
            else:
                (directory / filename).unlink()
        if not interrupted:
            pending.unlink()
        raise
