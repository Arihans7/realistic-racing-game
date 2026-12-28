"""The supercharger of the Ninja H2: its whistle and the chirp when the throttle shuts under pressure.

usage: python build_bike_sfx.py assets/audio/sfx

The pitch is measured: on the test bench recording (CREDITS.md) the whistle falls from 12.1 kHz at 13,200 rpm in step
with the engine, 55 waves per turn of the crank: six blades times the 9.2 : 1 of its gearing. The recordings with a
clear chirp have somebody talking over it, so whistle and chirp are made here.
"""
import sys
import numpy as np, soundfile as sf
from scipy.signal import butter, sosfilt
FS = 48000
rng = np.random.default_rng(5)

def ring(noise, lo, hi):
    """Noise between two pitches that repeats without a seam."""
    s = np.fft.rfft(noise); f = np.fft.rfftfreq(len(noise), 1 / FS); s[(f < lo) | (f > hi)] = 0
    y = np.fft.irfft(s, len(noise)); return y / y.std()

def whistle():
    n = 2 * FS; t = np.arange(n) / FS             # 4000 Hz: the game plays it at rpm / 60 * 55 / 4000
    sway = 1 + 0.16 * ring(rng.normal(size=n), 2, 14); out = np.zeros(n)
    for k, a in ((1, 1.0), (2, 0.16), (0.5, 0.10)): out += a * np.sin(2 * np.pi * 4000 * k * t + 0.5 * ring(rng.normal(size=n), 1, 9) * k)
    return (out * sway + 0.30 * ring(rng.normal(size=n), 3600, 4400) + 0.10 * ring(rng.normal(size=n), 2500, 7000)) * 0.12

def chirp(rate, top, bursts):
    """The pressed air turns back through the wheel again and again: a row of short falling whistles."""
    n = int(FS * (bursts / rate + 0.12)); out = np.zeros(n); at = 0.01
    for k in range(bursts):
        long = 0.72 / rate; m = int(long * FS); t = np.arange(m) / FS; p = t / long
        pitch = top * (1 - 0.055 * k) * (1.10 - 0.34 * p)
        env = np.minimum(p / 0.10, 1) * (1 - p) ** 1.3 * (0.86 ** k) * (0.7 if k == 0 else 1)
        tone = np.sin(2 * np.pi * np.cumsum(pitch) / FS); tone += 0.3 * np.sin(4 * np.pi * np.cumsum(pitch) / FS)
        air = sosfilt(butter(2, [top * 0.6, min(top * 1.7, 15000)], "band", fs=FS, output="sos"), rng.normal(size=m))
        i = int(at * FS); out[i:i + m] += env * (tone + 0.8 * air / air.std()); at += 1 / rate * (1 + 0.03 * k)
    return out / abs(out).max() * 0.7

if __name__ == "__main__":
    out = sys.argv[1]
    sf.write(f"{out}/blower.wav", whistle(), FS, subtype="PCM_16")
    for i, a in enumerate([(15.0, 5200, 7), (17.0, 4700, 5), (13.5, 5600, 8)]): sf.write(f"{out}/chirp_{i}.wav", chirp(*a), FS, subtype="PCM_16")
    print("RESULT four files")
