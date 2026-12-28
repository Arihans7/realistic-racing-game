"""Makes the horn of the traffic: two reeds a third apart, as in most cars. usage: python build_horn.py assets/audio/sfx/horn.wav"""
import sys, wave
import numpy as np
FS = 48000
t = np.arange(FS) / FS                       # whole numbers of waves in one second: it repeats without a click
x = np.zeros(FS)
for f, loud in ((415, 1.0), (498, .9)):
    for k in range(1, 22):
        formant = np.exp(-((k * f - 2300) / 1500) ** 2) + .35 * np.exp(-((k * f - 700) / 500) ** 2) + .05
        x += loud * formant / k ** .35 * np.sin(2 * np.pi * k * f * t + k * k * .7)
x = np.tanh(x / x.std() * .8); x *= .14 / x.std()
with wave.open(sys.argv[1], "wb") as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(FS)
    w.writeframes((np.clip(x, -.98, .98) * 32767).astype("<i2").tobytes())
