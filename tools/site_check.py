#!/usr/bin/env python3
"""26.7 banned-word check. Scans the built site (text, file names, alt text, metadata), the update feeds, the release
notes and the GitHub release text. Exits 1 on any hit. Usage: site_check.py <dir-or-file>..."""
import html
import json
import re
import sys
from pathlib import Path

WORDS = [
    # English
    'chat', 'chats', 'chatting', r'messag\w*', 'room', 'rooms', 'secret', 'secrets', 'secretly', 'private chat', 'hidden',
    'hide', r'partner\w*', r'coupl\w*', r'lov\w*', 'wipe', 'wiped', 'wiping', 'panic', r'pair\w*', 'encrypted chat',
    'girlfriend', 'boyfriend',
    # Hindi, transliterated and Devanagari
    'baat', 'baatcheet', 'batcheet', 'guftagu', 'sandesh', 'sandesha', 'kamra', 'kamre', 'raaz', 'raz', 'gupt', 'chhupa',
    'chupa', 'chhipa', 'saathi', 'sathi', 'jodi', 'jodii', 'jod', 'pyaar', 'pyar', 'ishq', 'prem', 'mohabbat', 'mitao',
    'ghabrahat', 'saaf', 'बातचीत', 'संदेश', 'कमरा', 'राज़', 'राज', 'गुप्त', 'छुपा', 'छिपा', 'साथी', 'जोड़ी', 'जोड़ा', 'प्यार', 'प्रेम',
    'इश्क', 'मोहब्बत', 'मिटाओ', 'घबराहट',
    # Telugu, transliterated and script
    'sandesam', 'sandesham', 'gadi', 'rahasyam', 'rahasya', 'daachina', 'dachina', 'jantha', 'janta', 'prema', 'premikudu',
    'premikuralu', 'tudichu', 'tudicheyi', 'bhayam', 'matladu', 'matlu', 'సందేశం', 'గది', 'రహస్యం', 'దాచిన', 'జంట', 'ప్రేమ',
    'తుడిచి', 'భయం', 'మాట్లాడు',
]
PATTERN = re.compile(r'(?<![\wऀ-ॿఀ-౿])(' + '|'.join(WORDS) + r')(?![\wऀ-ॿఀ-౿])', re.I)
TEXT = {'.html', '.xml', '.json', '.txt', '.md', '.js', '.css', '.svg', '.webmanifest'}
# Exact phrases that are allowed although they contain a banned word: chemistry and maths syllabus terms, and the HTML
# attribute for screen readers. Only these phrases pass; the bare words still fail. Keep this list short.
ALLOW = ['inert pair effect', 'lone pairs', 'lone pair', 'electron pairs', 'electron pair', 'pair of lines',
         'pair of straight lines', 'aria-hidden']


def visible(text: str, suffix: str) -> str:
    if suffix == '.html':
        text = re.sub(r'<(script|style)\b[^>]*>.*?</\1>', ' ', text, flags=re.S | re.I)
        attrs = ' '.join(m.group(2) for m in re.finditer(r'\b(alt|title|content|aria-label|placeholder|value)="([^"]*)"', text))
        text = re.sub(r'<[^>]+>', ' ', text) + ' ' + attrs
        text = html.unescape(text)
    if suffix == '.css':
        text = ' '.join(re.findall(r'content:\s*"([^"]*)"', text))  # only text the browser can show
    if suffix == '.js':
        text = ' '.join(re.findall(r"'([^'\n]*)'|\"([^\"\n]*)\"", text) and [a or b for a, b in re.findall(r"'([^'\n]*)'|\"([^\"\n]*)\"", text)])
    return text


def allowed(text: str) -> str:
    for a in ALLOW:
        text = re.sub(r'\s+'.join(map(re.escape, a.split())), ' ', text, flags=re.I)
    return text


def scan(paths):
    hits = []
    for root in paths:
        root = Path(root)
        files = [root] if root.is_file() else [p for p in root.rglob('*') if p.is_file()]
        for f in files:
            if 'node_modules' in f.parts or f.name.startswith('OFL-'):
                continue
            rel = str(f)
            for m in PATTERN.finditer(re.sub(r'[_\-./]', ' ', f.stem)):
                hits.append((rel, 'file name', m.group(0)))
            if f.suffix.lower() not in TEXT:
                continue
            try:
                body = f.read_text('utf-8')
            except UnicodeDecodeError:
                continue
            if 'katex' in f.parts:
                continue  # KaTeX's own stylesheet; it never shows words
            shown = allowed(visible(body, f.suffix.lower()))
            for m in PATTERN.finditer(shown):
                ctx = shown[max(0, m.start() - 30):m.end() + 30].replace('\n', ' ')
                hits.append((rel, ctx.strip(), m.group(0)))
    return hits


if __name__ == '__main__':
    targets = sys.argv[1:] or ['site/dist']
    found = scan(targets)
    for f, ctx, w in found:
        print(f'HIT {w!r} in {f}: …{ctx}…')
    print(f'{len(found)} hits')
    sys.exit(1 if found else 0)
