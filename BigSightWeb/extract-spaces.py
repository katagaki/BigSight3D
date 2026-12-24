import json
import sqlite3
import sys
import unicodedata
from pathlib import Path

db = sqlite3.connect(Path(sys.argv[1]).resolve().as_uri() + '?mode=ro', uri=True)
maps = json.loads(Path(__file__).with_name('c109.json').read_text())
spaces = {}
for day, block, number, side, wcid in db.execute("""
    SELECT c.day, b.name, c.spaceNo, c.spaceNoSub, e.WCId
    FROM ComiketCircleWC c
    JOIN ComiketBlockWC b ON b.comiketNo=c.comiketNo AND b.id=c.blockId
    JOIN ComiketCircleExtend e ON e.comiketNo=c.comiketNo AND e.id=c.id
    WHERE c.comiketNo=109
"""):
    key = (day, unicodedata.normalize('NFKC', block), number, side)
    assert key not in spaces
    spaces[key] = wcid

output = {}
for day in (1, 2, 3):
    for hall in ('E123', 'E7', 'W12', 'S12'):
        variant = day if (day == 2 and hall == 'W12' or day == 3 and hall.startswith('E')) else 1
        output[str(day)+hall] = [[spaces.pop((day, block, n, side), None) for side in (0, 1)]
                                for _, _, block, n, _ in maps[str(variant)+hall]['tables']]
assert not spaces
ids = [i for rows in output.values() for row in rows for i in row if i is not None]
assert len(ids) == len(set(ids)) == 33014
Path(__file__).with_name('spaces.json').write_text(json.dumps(output, separators=(',', ':'))+'\n')
