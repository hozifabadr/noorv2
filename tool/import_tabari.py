"""Export the verse-indexed classical Tabari text from the Tafsir Center DB.
Source: https://huggingface.co/datasets/tafsircenter/tafsir-mcp-data
CC BY 4.0. Only presentation line breaks are converted, all text is preserved.
Usage: python tool/import_tabari.py path/to/quran.db
"""
import json
import sqlite3
import sys
from pathlib import Path

root = Path(__file__).resolve().parents[1]
quran = json.loads((root / 'assets/data/quran.json').read_text(encoding='utf-8'))
dest = root / 'assets/data/tabari'
dest.mkdir(parents=True, exist_ok=True)
with sqlite3.connect(sys.argv[1]) as db:
    rows = db.execute('select sura,aya,tafsir from tafsir_tabary order by sura,aya').fetchall()
    assert len(rows) == 6236
    text = {(s, a): t for s, a, t in rows}
    expected = {(s['id'], a) for s in quran for a in range(1, len(s['verses']) + 1)}
    assert set(text) == expected and all(t.strip() for t in text.values())
    for s in quran:
        verses = [text[s['id'], a].replace('<br>', '\n').replace('<p>', '').replace('</p>', '\n')
                  for a in range(1, len(s['verses']) + 1)]
        (dest / f"{s['id']}.json").write_text(json.dumps(verses, ensure_ascii=False, separators=(',', ':')), encoding='utf-8')
print('Exported 114 surahs; 6236 verse-indexed entries.')
