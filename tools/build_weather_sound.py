"""Sounds of rain, storm and wet roads, from real recordings (freesound.org, see CREDITS.md).
usage: python build_weather_sound.py <recordings_dir> <out_dir>"""
import sys, numpy as np, soundfile as sf
from scipy.signal import butter, sosfiltfilt, resample_poly
FS = 48000; rec, out = sys.argv[1:3]; rng = np.random.default_rng(4)

def load(name, a, b):
    x, sr = sf.read(f"{rec}/{name}.mp3")
    x = (x.mean(1) if x.ndim > 1 else x)[int(a * sr):int(b * sr)]
    return resample_poly(x, FS // 300, sr // 300) if sr != FS else x
def band(x, lo, hi, order=2): return sosfiltfilt(butter(order, [lo, hi], "band", fs=FS, output="sos"), x)
def level(x, rate=0.5, power=1.0):
    e = np.sqrt(sosfiltfilt(butter(1, rate, "low", fs=FS, output="sos"), x * x).clip(1e-12)); return x / e ** power
def loop(x, fade=1.5):
    k = int(fade * FS); r = np.sqrt(np.linspace(0, 1, k)); y = x[k:].copy(); y[-k:] = x[-k:] * r[::-1] + x[:k] * r; return y
def save(name, x, rms):
    x = x - x.mean(); x *= rms / x.std(); x = np.where(abs(x) > 0.5, np.sign(x) * (0.5 + 0.45 * np.tanh((abs(x) - 0.5) / 0.45)), x)
    sf.write(f"{out}/{name}.wav", x, FS, subtype="PCM_16")
    p = abs(np.fft.rfft(x)) ** 2; f = np.fft.rfftfreq(len(x), 1 / FS)
    jump = abs(np.diff(np.r_[x[-200:], x[:200]])).max() / abs(np.diff(x)).max()
    print(f"{name:10s} {len(x)/FS:5.1f}s peak {abs(x).max():.2f} below 1 kHz {p[f<1000].sum()/p.sum()*100:3.0f}%  seam {jump:.2f}")

save("rain", loop(level(band(load("136971", 5, 27), 90, 15000))), 0.10)
save("rain_roof", loop(level(band(load("874299", 40, 62), 60, 12000), 0.4)), 0.11)
# a car right beside the microphone on a wet street: the hiss of tyres in water, without the engine below it
save("roll_wet", loop(level(band(load("578717", 7.0, 18.0), 380, 11000), 1.2)), 0.11)
save("storm", loop(level(band(load("104320", 6, 40), 50, 9000), 0.25, 0.75) * 1.0 + 0.0, 3.0), 0.11)
# a wiper: a rubber lip dragged over wet glass and back, a soft knock where it turns; exactly one stroke long
n = int(1.15 * FS); t = np.arange(n) / FS; s = rng.normal(0, 1, n * 3)
drag = band(s, 260, 1900, 1)[n:2 * n] * abs(np.sin(2 * np.pi * t / 1.15)) ** 1.6
knock = sum(np.exp(-np.maximum(t - a, 0) * 60) * (t >= a) * np.sin(2 * np.pi * 95 * (t - a)) for a in (0.02, 0.595))
save("wiper", drag / drag.std() + 1.6 * knock, 0.08)
