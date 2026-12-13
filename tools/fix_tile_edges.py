#!/usr/bin/env python3
"""Run after tools/make_desk_textures.js: the turbulence filter leaves the first row of a tile slightly off, which
shows as a faint line every tile when repeated. Replace that row with the blend of its neighbours (wrapping), so
the tile repeats without a seam."""
import sys, pathlib
from PIL import Image
d = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "app/assets/desk")
for f in sorted(d.glob("*.png")):
    im = Image.open(f).convert("RGBA"); w, h = im.size; px = im.load()
    for x in range(w):
        a, b = px[x, 1], px[x, h - 1]
        px[x, 0] = tuple((a[i] + b[i]) // 2 for i in range(4))
    for y in range(h):
        a, b = px[1, y], px[w - 1, y]
        px[0, y] = tuple((a[i] + b[i]) // 2 for i in range(4))
    im.save(f)
    print("fixed", f.name)
