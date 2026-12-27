"""Sound of the wheels on loose ground, from real recordings of cars (freesound.org, all CC0, see CREDITS.md).
usage: python build_ground.py <recordings_dir> <out_dir>
Real loose ground is mostly rumble and crunch below 1000 Hz. Anything made of short pure tones sounds like water instead."""
import sys, os, numpy as np, soundfile as sf
from scipy.signal import butter, sosfiltfilt, resample_poly
FS = 48000
rng = np.random.default_rng(11)

def load(name, a, b):
    x, sr = sf.read(f"{rec}/{name}.mp3")
    x = (x.mean(1) if x.ndim > 1 else x)[int(a * sr):int(b * sr)]
    return resample_poly(x, FS, sr) if sr != FS else x
def band(x, lo, hi, order=2): return sosfiltfilt(butter(order, [lo, hi], "band", fs=FS, output="sos"), x)
def level(x):
    """Evens out slow swells, keeps the crunch."""
    e = np.sqrt(sosfiltfilt(butter(1, 0.7, "low", fs=FS, output="sos"), x * x).clip(1e-9))
    return x / e
def loop(x, fade=0.8):
    k = int(fade * FS); r = np.sqrt(np.linspace(0, 1, k)); y = x[k:].copy(); y[-k:] = x[-k:] * r[::-1] + x[:k] * r
    return y
def save(name, x, rms=0.12):
    x = x - x.mean(); x *= rms / x.std()
    x = np.where(abs(x) > 0.5, np.sign(x) * (0.5 + 0.45 * np.tanh((abs(x) - 0.5) / 0.45)), x)
    sf.write(f"{out}/{name}.wav", x, FS, subtype="PCM_16")
    p = abs(np.fft.rfft(x)) ** 2; f = np.fft.rfftfreq(len(x), 1 / FS)
    print(f"{name:12s} {len(x)/FS:4.1f}s peak {abs(x).max():.2f}  below 1000 Hz {p[f < 1000].sum() / p.sum() * 100:.0f}%")

if __name__ == "__main__":
    rec, out = sys.argv[1:3]
    n = lambda s: rng.normal(0, 1, len(s))
    gravel = level(band(load("97605", 0.5, 15.5), 35, 9000))
    dirt = level(band(load("685233", 1, 13), 35, 6000))
    rub = level(band(load("251662", 1, 18), 90, 7000))
    save("roll_gravel", loop(gravel + 0.45 * np.resize(dirt, len(gravel))))
    save("roll_dirt", loop(dirt + 0.30 * gravel[:len(dirt)]))
    blades = band(n(dirt), 500, 2600, 1) * (1 + 0.3 * np.clip(band(n(dirt), 3, 14, 1) * 60, -1, 2))       # stalks brushing along the floor
    save("roll_grass", loop(dirt + 0.30 * blades / blades.std()))
    save("skid_loose", loop(rub + 0.9 * np.resize(dirt, len(rub))))
