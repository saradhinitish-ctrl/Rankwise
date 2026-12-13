#!/usr/bin/env python3
"""Libre Caslon's `tnum` feature also swaps text punctuation (. , : ; · quotes) for wide tabular forms. The app sets
tabular figures on every style (5.12 item 3) so numbers never shift; that should not open gaps after commas in prose.
Remove the text-punctuation entries from the font's tnum lookup. Figures and maths signs stay tabular. Idempotent."""
import pathlib
from fontTools.ttLib import TTFont
ROOT = pathlib.Path(__file__).resolve().parent.parent
PROSE = {'period', 'comma', 'colon', 'semicolon', 'periodcentered', 'quotedbl', 'quotesingle', 'underscore', 'paragraph', 'section', 'bar'}
for name in ['LibreCaslonText.ttf', 'LibreCaslonText-Italic.ttf']:
    path = ROOT / 'app/assets/fonts' / name
    font = TTFont(path)
    gsub = font['GSUB'].table
    lookups = {i for fr in gsub.FeatureList.FeatureRecord if fr.FeatureTag == 'tnum' for i in fr.Feature.LookupListIndex}
    removed = 0
    for i in lookups:
        for st in gsub.LookupList.Lookup[i].SubTable:
            st = getattr(st, 'ExtSubTable', st)
            for k in [k for k in st.mapping if k in PROSE]:
                del st.mapping[k]
                removed += 1
    font.save(path)
    print(f'{name}: removed {removed} prose punctuation entries from tnum')
