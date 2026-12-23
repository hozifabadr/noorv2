"""Import just the text, classical book/chapter headings and references from
open-hadith-data 0.1.0. Pass the original release zip, never edit hadith text.
Data: https://github.com/samt-qa/open-hadith-data/releases/tag/v0.1.0
"""
import gzip
import json
import sys
import zipfile
from pathlib import Path

root = Path(__file__).resolve().parents[1]
with zipfile.ZipFile(sys.argv[1]) as z:
    for name, expected in [('bukhari', 7481), ('muslim', 7733)]:
        raw = gzip.decompress(z.read(f'open-hadith-data-0.1.0/jsonl/{name}.jsonl.gz'))
        records = [json.loads(line) for line in raw.splitlines()]
        assert len(records) == expected
        assert len({r['id'] for r in records}) == expected
        assert all(r['text'].strip() for r in records)
        books = {}
        for r in records:
            k, b = r['kitab'], r['bab']
            book = books.setdefault(k['n'], {
                'id': k['n'], 'title': k['title'], 'chapters': {},
            })
            chapter = book['chapters'].setdefault((b['n'], b['title']), {
                'title': b['title'] or 'أحاديث الكتاب',
                'hadiths': [],
            })
            chapter['hadiths'].append({
                'id': r['id'],
                'numbers': [str(n) for n in r['numbers'].get('printed', [])],
                'standard': r['numbers'].get('abd_al_baqi'),
                'text': r['text'],
            })
        for book in books.values():
            book['chapters'] = list(book['chapters'].values())
        result = {
            'edition': records[0]['edition']['name'],
            'count': expected,
            'books': list(books.values()),
        }
        path = root / 'assets' / 'data' / f'hadith_{name}.json'
        path.write_text(json.dumps(result, ensure_ascii=False, separators=(',', ':')), encoding='utf-8')
        print(path.name, len(books), expected, path.stat().st_size)
