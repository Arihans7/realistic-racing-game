"""Synthesises the surf loop. usage: python build_surf.py <out.wav>"""
import sys, numpy as np, soundfile as sf
from scipy.signal import butter, sosfiltfilt
FS = 48000; n = 15 * FS; t = np.arange(n) / FS; rng = np.random.default_rng(31)
noise = lambda lo, hi, o=2: sosfiltfilt(butter(o, [lo, hi], "band", fs=FS, output="sos"), rng.normal(0, 1, n))
unit = lambda x: x / x.std()
sea = 0.22 * unit(noise(50, 700))
for at, long, loud in [(0.0, 5.2, 1.0), (4.1, 4.6, 0.75), (7.6, 5.6, 0.95), (11.2, 4.4, 0.7)]:
    u = (t - at) / long            # each wave: a dull rise, a bright crash, a long hiss
    rise = np.exp(-((u - 0.28) / 0.13) ** 2)
    hiss = np.where(u < 0.3, np.exp(-((u - 0.3) / 0.05) ** 2), np.exp(-(np.maximum(u, 0.3) - 0.3) * 4.2))
    sea += loud * (rise * unit(noise(45, 420)) + 0.8 * hiss * unit(noise(400, 7500, 1)))
k = FS; r = np.sqrt(np.linspace(0, 1, k)); y = sea[k:].copy(); y[-k:] = sea[-k:] * r[::-1] + sea[:k] * r
y -= y.mean(); y *= 0.13 / y.std(); y = np.tanh(y / 0.6) * 0.6
sf.write(sys.argv[1], y, FS, subtype="PCM_16")
j = abs(np.diff(np.r_[y[-200:], y[:200]])).max() / abs(np.diff(y)).max()
print("surf %.1f s, peak %.2f, jump at the seam %.2f of the largest step elsewhere" % (len(y) / FS, abs(y).max(), j))
