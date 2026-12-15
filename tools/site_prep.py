#!/usr/bin/env python3
"""Prepares the website's inputs (section 26): self-hosted Latin-subset fonts, the grain, Practice-only screenshots,
KaTeX's own CSS and fonts, and the real numbers shown on the site. Run before `npm run build` in site/."""
import json
import re
import shutil
from pathlib import Path

from fontTools import subset

ROOT = Path(__file__).resolve().parent.parent
SITE = ROOT / 'site'
PUB = SITE / 'public'

LATIN = ('U+0000-00FF,U+0131,U+0152-0153,U+02BB-02BC,U+02C6,U+02DA,U+02DC,U+2000-206F,U+2074,U+20AC,U+20B9,'
         'U+2122,U+2190-2193,U+2212,U+2215,U+2713,U+FEFF,U+FFFD')
# Source file -> (web file, licence file suffix). The Practice book faces: Fell for heads, Caslon for text.
FONTS = {'IMFellEnglish-Regular.ttf': ('fell.woff2', 'imfellenglish'), 'IMFellEnglish-Italic.ttf': ('fell-italic.woff2', 'imfellenglish'),
         'IMFellEnglishSC-Regular.ttf': ('fell-sc.woff2', 'imfellenglish'), 'LibreCaslonText.ttf': ('caslon.woff2', 'librecaslontext'),
         'LibreCaslonText-Italic.ttf': ('caslon-italic.woff2', 'librecaslontext'), 'ReenieBeanie.ttf': ('reenie.woff2', 'reeniebeanie'),
         'JetBrainsMono.ttf': ('jetbrains-mono.woff2', 'JetBrainsMono')}

# Practice screens only (26.4: the private area is never in any screenshot). Day first, Night as a stand-in.
SHOTS = ['today', 'question', 'mock_cbt', 'mock_result', 'formulas', 'stats', 'chapters', 'tests', 'today_android']
NEVER = re.compile(r'thread|pair|desk|health|room|chat|call', re.I)


def fonts():
    out = PUB / 'fonts'
    out.mkdir(parents=True, exist_ok=True)
    for src, (dst, lic) in FONTS.items():
        opts = subset.Options()
        opts.flavor = 'woff2'
        opts.layout_features = ['*']
        opts.hinting = False  # modern browsers barely use TrueType hints; dropping them keeps every page under 300 KB
        opts.name_IDs = ['*']
        f = subset.load_font(str(ROOT / 'app/assets/fonts' / src), opts)
        s = subset.Subsetter(opts)
        s.populate(unicodes=subset.parse_unicodes(LATIN))
        s.subset(f)
        subset.save_font(f, str(out / dst), opts)
        shutil.copy(ROOT / f'app/assets/fonts/OFL-{lic}.txt', out / f'OFL-{lic}.txt')
        print(f'font {dst} {(out / dst).stat().st_size // 1024} KB')


def shots():
    out = SITE / 'src/assets/shots'
    if out.exists():
        shutil.rmtree(out)
    out.mkdir(parents=True)
    review = ROOT / 'docs/review'
    for name in SHOTS:
        for cand in (f'{name}_day.png', f'{name}_night.png', f'{name}.png'):
            p = review / cand
            if p.exists():
                assert not NEVER.search(cand), cand
                shutil.copy(p, out / f'{name}.png')
                print('shot', cand)
                break
        else:
            raise SystemExit(f'missing screenshot for {name}: run tools/export_review.sh')


def katex():
    dist = SITE / 'node_modules/katex/dist'
    out = PUB / 'katex'
    if out.exists():
        shutil.rmtree(out)
    (out / 'fonts').mkdir(parents=True)
    shutil.copy(dist / 'katex.min.css', out / 'katex.min.css')
    for f in (dist / 'fonts').glob('*.woff2'):
        shutil.copy(f, out / 'fonts' / f.name)


def facts():
    qs = json.loads((ROOT / 'shared/content/questions.json').read_text())
    syl = json.loads((ROOT / 'shared/content/syllabus.json').read_text())
    mock_src = (ROOT / 'app/lib/practice/mock.dart').read_text()
    m = re.search(r'four full mocks', mock_src)
    units = {s['name']: len(s['units']) for s in syl['subjects']}
    data = {
        'questions': len(qs),
        'chapters': sum(units.values()),
        'mocks': 4 if m else 0,
        'ads': 0,
        'units': units,
        'sources': sorted({q['source'] for q in qs}),
        'version': re.search(r"appVersion = '([^']+)'", (ROOT / 'app/lib/ui/screens/settings.dart').read_text()).group(1),
    }
    (SITE / 'src/data').mkdir(parents=True, exist_ok=True)
    (SITE / 'src/data/facts.json').write_text(json.dumps(data, indent=2) + '\n')
    shutil.copy(ROOT / 'shared/content/syllabus.json', SITE / 'src/data/syllabus.json')
    print('facts', data)


if __name__ == '__main__':
    fonts()
    shutil.copy(ROOT / 'shared/design/grain.png', PUB / 'grain.png')
    shots()
    katex()
    facts()
