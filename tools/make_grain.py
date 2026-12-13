#!/usr/bin/env python3
"""256x256 tileable blue-noise-ish monochrome grain PNG (< 20 KB). Seeded, so output is reproducible."""
import pathlib, numpy as np
from PIL import Image
ROOT = pathlib.Path(__file__).resolve().parent.parent
def main():
    rng = np.random.default_rng(7331)
    white = rng.random((256, 256))
    # high-pass filter in the (circular) frequency domain => blue-ish noise that tiles seamlessly
    f = np.fft.fft2(white); fy = np.fft.fftfreq(256)[:, None]; fx = np.fft.fftfreq(256)[None, :]
    r = np.sqrt(fx ** 2 + fy ** 2); f *= np.clip(r / 0.25, 0, 1)
    n = np.real(np.fft.ifft2(f)); n = (n - n.min()) / (n.max() - n.min())
    out = ROOT / 'shared/design/grain.png'
    levels = 4  # few grey levels keeps the PNG small; tiny dither noise at 3.5% opacity is invisible anyway
    idx = np.floor(n * levels).clip(0, levels - 1).astype('uint8')
    img = Image.fromarray(idx, 'P')
    grey = [round(i * 255 / (levels - 1)) for i in range(levels)]  # 0, 85, 170, 255: full-range monochrome noise
    img.putpalette([g for v in grey for g in (v, v, v)])
    img.save(out, optimize=True, bits=2)
    check = np.asarray(Image.open(out).convert('L'), dtype=float)
    assert 100 < check.mean() < 155, f'grain must be mid-grey on average, got {check.mean():.1f}'
    size = out.stat().st_size
    print('wrote', out, size, 'bytes')
    assert size < 20_000, 'grain PNG must stay under 20 KB'
if __name__ == '__main__': main()
