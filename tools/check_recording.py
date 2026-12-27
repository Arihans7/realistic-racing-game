"""Measures a recording of the game: level, clipping, and whether the engine note climbs with revs."""
import sys, numpy as np, soundfile as sf
for path in sys.argv[1:]:
    x, sr = sf.read(path)
    if len(x) < sr: print(path, 'too short'); continue
    m = x.mean(1) if x.ndim > 1 else x
    clip = (abs(x) > 0.985).mean() * 100
    secs = [m[int(a * sr):int((a + .5) * sr)] for a in np.arange(0, len(m) / sr - .5, 1)]
    lev = ' '.join(f"{20*np.log10(s.std()+1e-9):.0f}" for s in secs)
    cen = ' '.join(f"{(np.fft.rfftfreq(len(s),1/sr)*(a:=abs(np.fft.rfft(s))**2)).sum()/(a.sum()+1e-12):.0f}" for s in secs)
    print(f"{path[-14:]} {len(m)/sr:.1f}s peak {abs(x).max():.2f} clipped {clip:.3f}%  dB/s: {lev}  tone Hz/s: {cen}")
