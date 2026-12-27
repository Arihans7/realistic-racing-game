"""Builds the other car sounds. usage: python build_sfx.py <recordings_dir> <out_dir>
Tyre squeal, cabin wind and air release start from CC0 recordings; the rest is synthesised.
Loose ground: build_ground.py."""
import sys, os, numpy as np, soundfile as sf
from scipy.signal import butter, sosfiltfilt, sosfilt, resample_poly
FS = 48000
rec, out = sys.argv[1:3]
os.makedirs(out, exist_ok=True)
rng = np.random.default_rng(7)

def load(name):
    x, sr = sf.read(f"{rec}/{name}")
    x = x if x.ndim == 1 else x.mean(1)
    return x if sr == FS else resample_poly(x, FS, sr)
def band(x, lo, hi, order=2):
    return sosfiltfilt(butter(order, [lo, hi], "band", fs=FS, output="sos"), x)
def loop(x, fade=0.25):
    """Fold the end over the start so the file repeats smoothly."""
    k = int(fade * FS); r = np.sqrt(np.linspace(0, 1, k))
    y = x[k:].copy(); y[-k:] = x[-k:] * r[::-1] + x[:k] * r
    return y
def save(name, x, rms=0.12):
    x = x - x.mean(); x = x * rms / (x.std() + 1e-9)
    p = abs(x).max()
    if p > 0.95: x = np.tanh(x / 0.6) * 0.6 if p > 1.6 else x * 0.95 / p
    sf.write(f"{out}/{name}.wav", np.clip(x, -0.98, 0.98), FS, subtype="PCM_16")
    print(f"{name:14s} {len(x)/FS:5.2f}s peak {abs(x).max():.2f} rms {x.std():.2f}")
def steady(x, seconds):
    """The stretch whose loudness changes least, ignoring quiet parts."""
    n = int(seconds * FS); h = 2400
    e = np.array([x[i:i + h].std() for i in range(0, len(x) - h, h)]); w = n // h
    best = min(range(max(1, len(e) - w)), key=lambda i: e[i:i + w].std() / (e[i:i + w].mean() + 1e-9) + 2 * (e[i:i + w].mean() < 0.6 * e.max()))
    return x[best * h: best * h + n]
def grains(seconds, rate, lo, hi, length):
    x = np.zeros(int(seconds * FS) + 4800)
    for _ in range(int(rate * seconds)):
        i = rng.integers(0, len(x) - 4800); n = int(length * FS * rng.uniform(0.4, 1.6)); f = rng.uniform(lo, hi)
        t = np.arange(n) / FS
        x[i:i + n] += rng.exponential(1) * np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) * np.exp(-t * 5 / (n / FS)) * rng.uniform(.3, 1)
    return x[:int(seconds * FS)]

save("squeal", loop(band(steady(load("2371.wav"), 2.4), 250, 9000), 0.4))
n = 4 * FS
save("roll_tarmac", loop(band(rng.normal(0, 1, n), 45, 260) * 1.0 + 0.5 * band(rng.normal(0, 1, n), 600, 1400), 0.4))
wind = steady(load("1714.wav"), 6)
hiss = band(rng.normal(0, 1, len(wind)), 250, 3000, 1)
save("wind", loop(wind / wind.std() * 0.7 + hiss / hiss.std(), 0.6))
t = np.arange(2 * FS) / FS
save("turbo", np.sin(2 * np.pi * 4000 * t) + 0.35 * np.sin(2 * np.pi * 8000 * t) + 0.5 * loop(band(rng.normal(0, 1, len(t) + FS // 4), 3000, 7000), 0.25), 0.08)
save("gear_whine", sum(a * np.sin(2 * np.pi * f * t) for f, a in [(600, 1), (1200, .5), (1800, .22), (900, .3)]), 0.1)
air = load("1486.wav"); air = air[air.size // 3:][:int(.45 * FS)]
te = np.arange(len(air)) / FS
save("blowoff", band(air, 900, 11000) * np.minimum(1, te / .008) * np.exp(-te * 9) * (1 + .5 * np.sin(2 * np.pi * 34 * te)), 0.1)
for i in range(4):
    te = np.arange(int(.35 * FS)) / FS
    f = rng.uniform(75, 130)
    x = np.sin(2 * np.pi * f * te * (1 - te * .6)) * np.exp(-te * 26) + band(rng.normal(0, 1, len(te)), 250, 5000) * np.exp(-te * 55) * 1.6
    x = np.tanh(3 * x) * np.minimum(1, te / .0006)
    save(f"pop_{i}", x, 0.14)
for i in range(3):
    te = np.arange(int(.9 * FS)) / FS
    x = sum(rng.uniform(.4, 1) * np.sin(2 * np.pi * f * te + rng.uniform(0, 6)) * np.exp(-te * d) for f, d in zip(rng.uniform(70, 1700, 16), rng.uniform(7, 30, 16)))
    x = x * .3 + band(rng.normal(0, 1, len(te)), 80, 6000) * np.exp(-te * 28) * 2 + .5 * grains(.9, 120, 1500, 6500, .012)[:len(te)] * np.exp(-te * 6)
    save(f"impact_{i}", np.tanh(1.5 * x) * np.minimum(1, te / .001), 0.14)
te = np.arange(int(.12 * FS)) / FS
save("shift", band(rng.normal(0, 1, len(te)), 200, 2200) * np.exp(-te * 60) + np.sin(2 * np.pi * 140 * te) * np.exp(-te * 45), 0.08)
