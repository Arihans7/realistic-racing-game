"""Repeating 3D noise for the clouds: r = billowing shape, g = fine erosion. usage: bake_clouds.py <out.gz>"""
import sys, gzip
import numpy as np
from scipy.spatial import cKDTree
N = 96; rng = np.random.default_rng(5)
c = (np.stack(np.meshgrid(*[np.arange(N)] * 3, indexing="ij"), -1).reshape(-1, 3) + 0.5) / N
def worley(k):
    g = np.stack(np.meshgrid(*[np.arange(k)] * 3, indexing="ij"), -1).reshape(-1, 3)
    d, _ = cKDTree((g + rng.random(g.shape)) / k, boxsize=1).query(c, workers=-1)
    return 1 - np.clip(d * k / 1.05, 0, 1).reshape(N, N, N)
def smooth_noise(k):
    f = np.fft.fftfreq(N, 1 / N); r = np.sqrt(f[:, None, None] ** 2 + f[None, :, None] ** 2 + f[None, None] ** 2)
    v = np.fft.ifftn(np.fft.fftn(rng.standard_normal((N,) * 3)) * np.exp(-((r - k) / (k * 0.5)) ** 2)).real
    return v / v.std()
def unit(a): lo, hi = np.percentile(a, (0.5, 99.5)); return np.clip((a - lo) / (hi - lo), 0, 1)
p = unit(smooth_noise(3) + 0.5 * smooth_noise(6) + 0.25 * smooth_noise(12)); w = 0.625 * worley(4) + 0.25 * worley(8) + 0.125 * worley(16)
shape = unit(p * 0.45 + unit(w) * 0.55); fine = unit(0.6 * worley(10) + 0.3 * worley(20) + 0.1 * worley(32))
gzip.open(sys.argv[1], "wb", 6).write((np.stack([shape, fine], -1) * 255 + 0.5).astype(np.uint8).tobytes())
