#!/usr/bin/env python3
"""WCAG contrast check over the 'pairs' table in shared/design/tokens.json. Exit 1 on any failure."""
import json, pathlib, sys
ROOT = pathlib.Path(__file__).resolve().parent.parent
def lum(h):
    h = h.lstrip('#'); r, g, b = (int(h[i:i+2], 16) / 255 for i in (0, 2, 4))
    f = lambda c: c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4
    return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b)
def ratio(a, b):
    la, lb = sorted((lum(a), lum(b)), reverse=True); return (la + 0.05) / (lb + 0.05)
def main():
    t = json.loads((ROOT / 'shared/design/tokens.json').read_text())
    bad = 0
    for mode, pairs in t['pairs'].items():
        for fg, bg, need in pairs:
            c = t['colors'][mode]; r = ratio(c[fg], c[bg]); ok = r >= need
            print(f"{'ok  ' if ok else 'FAIL'} {mode:5} {fg:14} on {bg:14} {r:5.2f} (need {need})")
            bad += not ok
    sys.exit(1 if bad else 0)
if __name__ == '__main__': main()
