import json
import sqlite3
import sys
from pathlib import Path

import cv2
import numpy as np

db = sqlite3.connect(Path(sys.argv[1]).resolve().as_uri() + '?mode=ro', uri=True)


def cells(name):
    blob, = db.execute('SELECT image FROM ComiketCommonImage WHERE comiketNo=109 AND name=?',
                       ('LWMP' + name,)).fetchone()
    gray = cv2.imdecode(np.frombuffer(blob, np.uint8), cv2.IMREAD_GRAYSCALE)
    stats = cv2.connectedComponentsWithStats((gray > 90).astype('uint8'))[2]
    for x, y, w, h, _ in sorted(stats.tolist(), key=lambda r: (r[1], r[0])):
        if w == h == 39:
            tile = gray[y+4:y+34, x+4:x+34]
            yield (x+19)/40, (y+19)/40, (tile < tile.max()/2).astype('int16').flatten()


# First occurrences of the printed numbers in East 1–3, in raster order.
numbers = [*range(73, 22, -1), 74, 22, 75, 21, 76, 20, 77, 78, 19,
           79, 18, 80, 17, 16, 81, 15, 82, 14, 83, 13, 84, 12, 85, 11, 86, 10, 87,
           9, 88, *range(8, 0, -1), 93, 94, 95]
templates = {}
for x, y, tile in cells('1E123'):
    if tile.tobytes() not in templates:
        templates[tile.tobytes()] = tile
assert len(templates) == len(numbers)
samples = np.stack(list(templates.values()))


def row(y, xs, letters):
    assert len(xs) == len(letters)
    return [(x, y, label) for x, label in zip(xs, letters)]


def layout(key):
    if key.endswith('E123'):
        xs = [*range(5, 36, 3), *range(39, 79, 3), *range(82, 113, 3)]
        marks = row(22, xs, 'ユヤモメムミマホヘフヒハノネヌニナトテツチタソセスシサコケクキカオエウイ')
        edge = lambda x, y: 'ア' if y < 3 or x < 2 or x > 115 else None
    elif key.endswith('E7'):
        xs = [7, 10, 13, 16, 21, 24, 27, 33, 36, 39, 42, 45]
        marks = row(19, xs, 'MLKJIHGFEDCB') + row(48, xs[:8], 'WVUTSRQP')
        if key[0] != '3':
            marks += [(36, 48, 'O'), (39, 42, 'N')]
        edge = lambda x, y: 'A' if y < 3 or x < 4 or (y > 32 and x > 40 or y > 52 and x > 34) else None
    elif key.endswith('W12'):
        xs = [5, 8, 11, 15, 18, 22, 25, 28, 31, 36, 39]
        marks = row(11, xs + [90-x for x in xs[::-1]], 'ふひはのねぬになとてつちたそせすしさこけくき')
        marks += row(56, [5, 8, 11, 15, 18, 72, 75, 79, 82, 85], 'むみまほへかおえうい')
        edge = lambda x, y: ('め' if x < 45 else 'あ') if (
            y < 2 or y > 64 or x < 2 or x > 88 or (y > 21 and 20 < x < 70)) else None
    else:
        marks = sum([row(y, range(3, 58, 3), 'tsrqponmlkjihgfedcb') for y in (11, 20)], [])
        edge = lambda x, y: 'a' if y < 3 or y > 31 or x < 2 or x > 59 else None
    tables = []
    for x, y, tile in cells(key):
        diff = np.abs(samples - tile).sum(axis=1)
        assert diff.min() < 25, (key, x, y)
        number = numbers[diff.argmin()]
        wall = edge(x, y)
        u, v, label = min((m for m in marks if (not key.endswith('W12') or (m[1] > 32) == (y > 32)) and (m[2] != 'N' or y > 33)), key=lambda m: (m[0]-x)**2 + .01*(m[1]-y)**2)
        face = (1 if x > u else -1) if not wall else (
            2 if y < 3 else -2 if y > 64 or (key.endswith('S12') and y > 31)
            else 1 if x < 4 or 45 < x < 70 and key.endswith('W12') else -1)
        tables.append([x, y, wall or label, number, face])
    assert len({(t[2], t[3]) for t in tables}) == len(tables)
    if key.endswith('E123'):
        marks += row(1.6, [4, 16, 25.5, 39, 55.5, 64, 77.5, 95, 104], 'ア'*9)
        marks += [(x, y, 'ア') for x in (.7, 116.4) for y in (7, 14, 22, 33)]
    elif key.endswith('E7'):
        marks += [(x, y, 'A') for x, y in [(23, 1.5), (49.5, 34), (2.5, 39),
                  (46.5, 39), (42.5, 49), (39, 52), (2.5, 61), (35, 63)]]
    elif key.endswith('W12'):
        marks += row(.7, [8, 14, 22.5, 31, 54, 59, 67.5, 76], 'めめめめああああ')
        marks += [(x, y, label) for x, label in [(.7, 'め'), (89.4, 'あ')]
                  for y in (7.5, 13.5, 21.5, 31.5, 42, 51, 57.5)]
    else:
        marks += row(1.7, [4, 7, 14.5, 30.5, 41, 47.5], 'a'*6)
        marks += [(.5, 22, 'a'), (60.5, 30, 'a'), (23, 31.7, 'a')]
    return dict(tables=tables, marks=marks)


data = {key: layout(key) for key in ('1E123', '3E123', '1E7', '3E7', '1W12', '2W12', '1S12')}
Path(__file__).with_name('c109.json').write_text(json.dumps(data, ensure_ascii=False, separators=(',', ':'))+'\n')
