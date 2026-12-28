"""Engine loops cut from a real recording of the car (which recording belongs to which car: CREDITS.md).

usage: python build_recorded_engine.py <gt|supercar|rally|offroad|s1000rr|ninja> <recording>[+<further recordings>] <out_dir>

The engine speed is followed through the whole recording, then every stretch near a wanted speed is re-timed by
crank angle, so its note stands still. Many short pieces from different pulls, all lined up by firing, are joined to
one loop without a seam. All loops hold whole engine cycles in the same phase, so the game can fade between them.
"""
import sys, os, json, tempfile
import numpy as np
import soundfile as sf
from scipy.signal import resample_poly
from scipy.ndimage import gaussian_filter1d
from scipy.fft import next_fast_len
from concurrent.futures import ProcessPoolExecutor

FS = 48000
SECONDS = 3.2
REACH = (1.07, 1.10, 1.14, 1.20)      # a stretch may be this factor away from the wanted speed; wider only where the recording has too little
# seconds of the recording. use: parts worth listening to (None: all). on: full throttle, off: throttle shut, still: standing at idle
# (talk, passing traffic and distant shots left out; None: found from the engine speed itself). close: the microphone right behind the exhaust, these come first.
# score: how much each order of the engine counts when its speed is looked for.
# lock: the orders whose phase gives the exact crank angle, with the time in seconds it is averaged over.
# known: (from, to, slowest, fastest) where the engine speed is known within limits.
# more: parts of the further recordings; they fill the gaps of the first and get its tone, taken around ref_rpm (with prefer=1 they come first for full throttle).
# speeds: the loops to make, instead of evenly spread ones. slowed: speeds hardly recorded, made from the loop named here with its firing pulses spaced out.
# coast: the further recordings come first for coasting.
# either: below this speed the throttle hardly matters to the sound, so that all pieces may be used.
# long: only the parts in use are read, for recordings of many minutes.
# clean: only this share of the pieces is used, those with the least talk and wind between the engine's own notes.
SIXES = ((3, 0.045), (3, 0.020), (6, 0.020))
EIGHT = dict(score={1.5: 1.2, 2.5: 1, 4: 1.2, 3: .5, 5.5: .6, 6.5: .4, 2: .2, 1.25: -.4, 1.75: -.4, 2.25: -.4, 2.75: -.4, 3.75: -.4, 4.25: -.4},
    agile=7, lock=((4, 0.045), (4, 0.020)), clean=0.5, on=None, off=None)
# four in line, fires on order 2; the collector joins them in pairs, so that the orders between sound nearly as loud
FOUR = dict(score={2: 1.6, 4: 1, 1: .5, 6: .5, 3: .3, 8: .3, 1.25: -.4, 1.75: -.4, 2.25: -.4, 2.75: -.4, 3.75: -.3}, agile=9, lock=((2, 0.045), (2, 0.020), (4, 0.020)), long=True, on=None, off=None)
CARS = {
    # twin-turbo V6, fires on order 3
    "gt": dict(points=11, off_points=10, idle=1000, limit=7050, top=7600, use=None,
        score={3: 1.6, 6: 1, 1.5: .5, 4.5: .5, 9: .4, 2.25: -.5, 3.75: -.5, 5.25: -.4}, agile=7,
        on=[(51.2, 57.0), (79.9, 84.8), (114.3, 122.9), (135.6, 146.0), (153.2, 156.0), (161.8, 165.4), (183.2, 189.2), (191.2, 201.5)],
        off=[(47.9, 50.7), (57.6, 63.7), (85.3, 88.6), (99.4, 101.2), (102.9, 106.8), (125.9, 129.0), (146.6, 152.4), (156.6, 159.8), (166.0, 182.8), (202.4, 209.2)],
        close=[(125.0, 210.0), (213.0, 239.0)], still=[(22.0, 40.0), (129.5, 135.0), (214.5, 238.0)]),
    # V12, fires on order 6; each bank of six on order 3
    "supercar": dict(points=12, off_points=10, idle=1000, limit=8000, top=8600,
        use=[(12.0, 27.0), (45.0, 69.0), (82.0, 128.0), (128.0, 162.0), (243.0, 276.0), (374.0, 390.0), (409.0, 424.0), (441.0, 479.5), (578.0, 605.0)],
        score={6: 1.4, 3: .7, 12: .5, 9: .4, 1.5: .4, 4.5: .4, 7.5: .3, 5.25: -.5, 6.75: -.5, 3.75: -.4, 2.25: -.4}, agile=9,
        on=None, off=None, close=[(45.0, 162.0), (243.0, 276.0), (409.0, 418.0), (460.0, 479.5), (578.0, 605.0)], still=[(105.5, 110.0), (122.5, 127.5), (374.5, 389.5)]),
    # twin-turbo V8 with a cross-plane crank: fires on order 4, and each bank burbles on 1.5 and 2.5
    "rally": dict(EIGHT, top=7300, ref_rpm=4200, either=2600, slowed={1400: 2450, 2050: 2450}, speeds=dict(on=[860, 1400, 2050, 2450, 2950, 3500, 4100, 4800, 5500, 6200, 6900], off=[860, 1400, 2050, 2450, 2950, 3500, 4100, 4800]),
        use=[(74.9, 77.4), (77.9, 120.6), (123.8, 129.7), (130.8, 140.7)], more=[[(37.0, 316.0)]], known=[(74.9, 77.4, 770, 840)], still=[(75.0, 77.3)]),
    "offroad": dict({**EIGHT, "clean": 0.35}, top=6700, ref_rpm=4700, either=1700, prefer=1, slowed={700: 1220, 2000: 2400}, speeds=dict(on=[700, 1220, 1600, 2000, 2400, 2900, 3450, 4100, 4800, 5500, 6250], off=[700, 1220, 1600, 2000, 2400, 2900, 3450, 4250, 4900]),
        use=[(0.0, 14.8), (16.2, 44.5), (49.2, 115.5), (118.0, 134.0), (139.6, 169.0)], more=[[(0.4, 18.7), (18.7, 31.6)], [(90.2, 93.7), (100.3, 106.0), (107.2, 109.4)]], known=[(141.8, 146.0, 1130, 1330)], still=[(142.0, 145.9)]),
    "s1000rr": dict(FOUR, top=14700, ref_rpm=8000, either=1900,
        slowed={2000: 2750}, clean=0.6,
        speeds=dict(on=[1400, 2000, 2750, 3600, 4600, 5700, 6900, 8200, 9600, 11100, 12600, 14000], off=[1400, 2000, 2750, 3600, 4600, 5700, 6900, 8200, 9600, 11100, 12600]),
        use=[(36.5, 48.5), (112.0, 146.0), (196.0, 235.0), (240.0, 288.0), (314.0, 330.0), (346.0, 366.0), (411.0, 421.0), (484.0, 494.0), (496.5, 507.0), (507.5, 530.0)],
        more=[[(5.0, 45.0), (168.0, 173.4), (205.0, 222.0), (307.5, 322.0), (355.0, 392.0), (412.0, 437.0), (454.0, 460.0)]],
        known=[(10168.0, 10173.4, 1300, 1560), (10429.5, 10437.0, 1240, 1480)], still=[(10168.0, 10173.4), (10429.5, 10437.0)]),
    # the pulls of a Ninja H2 on a test bench; an H2R on another one adds coasting, another H2 the idling
    "ninja": dict(FOUR, top=14300, ref_rpm=8000, either=1900,
        slowed={2100: 2850}, clean=0.35, coast=1,
        speeds=dict(on=[1400, 2100, 2850, 3700, 4700, 5800, 7000, 8300, 9700, 11100, 13500], off=[1400, 2100, 2850, 3700, 4700, 5800, 7000, 8300, 9700, 11100, 12200]),
        use=[(505.0, 531.5), (910.6, 916.4), (927.0, 942.0), (1364.0, 1402.5), (1421.6, 1426.8), (1456.0, 1473.0), (1476.8, 1484.5), (1844.0, 1855.5), (1874.0, 1894.0)],
        more=[[(23.0, 62.0), (98.0, 183.0), (209.0, 243.0)], [(735.0, 738.6), (739.2, 742.5), (748.0, 754.6), (755.2, 759.5), (760.0, 767.5)]],
        known=[(20735.0, 20742.5, 1400, 1600), (20748.0, 20754.6, 1450, 1650), (20755.2, 20767.5, 1260, 1460)], still=[(20735.0, 20738.6), (20739.2, 20742.5), (20748.0, 20754.6), (20755.2, 20759.5), (20760.0, 20767.5)]),
}

def excerpts(paths, car):
    """Only the parts in use, one after the other; every time in the settings moves along with them.
    Times in the further recordings count from 10000, 20000 and so on."""
    first = sum(b - a for a, b in car["use"]); lift = 10000
    parts = [(0, a, b) for a, b in car["use"]] + [(k, a, b) for k, spans in enumerate(car["more"], 1) for a, b in spans]; x, at, where = [], 0.0, []
    for k, a, b in parts:
        y, sr = sf.read(paths[k], start=int(a * FS), stop=int(b * FS)); assert sr == FS
        y = y.mean(1) if y.ndim > 1 else y; x.append(y); where.append((a + lift * k, b + lift * k, at)); at += len(y) / FS
    new = lambda t: next(n + min(t, b) - a for a, b, n in where if a <= t <= b)
    car["use"] = [(n, n + b - a) for a, b, n in where]; car["more"] = []; car["join"] = first
    car["close"] = [(0, first)]
    car["known"] = [(new(a), new(b), lo, hi) for a, b, lo, hi in car["known"]]; car["still"] = [(new(a), new(b)) for a, b in car["still"]]
    return x

def follow(x, car, start=0.0):
    """Engine speed 50 times a second: the path through the spectrum that keeps the engine's firing orders brightest."""
    y = resample_poly(x, 1, 8); fs = FS // 8; hop = fs // 50; n = 1024; N = 8192
    fr = np.lib.stride_tricks.sliding_window_view(np.pad(y, n // 2), n)[::hop] * np.hanning(n)
    m = np.log(abs(np.fft.rfft(fr, N, axis=1)) + 1e-4)
    m -= np.median(m, 1, keepdims=True)
    f = np.fft.rfftfreq(N, 1 / fs); r = np.geomspace(650, car["top"], 420)
    at = lambda order: np.stack([np.interp(r / 60 * order, f, row) for row in m])
    score = sum(w * at(o) for o, w in car["score"].items())
    for a, b, lo, hi in car.get("known", []):
        t = start + np.arange(len(score)) / 50
        score[np.ix_((t >= a) & (t <= b), (r < lo) | (r > hi))] -= 50
    T, K = score.shape; step = np.arange(-car["agile"], car["agile"] + 1); cost = np.zeros(K); back = np.zeros((T, K), int)
    for t in range(T):
        c = np.stack([np.roll(cost, s) - 0.12 * abs(s) for s in step])
        for i, s in enumerate(step):
            if s > 0: c[i, :s] = -1e9
            if s < 0: c[i, s:] = -1e9
        b = c.argmax(0); back[t] = np.arange(K) - step[b]; cost = c.max(0) + score[t]
    k = int(cost.argmax()); path = np.zeros(T, int)
    for t in range(T - 1, -1, -1): path[t] = k; k = back[t, k]
    return gaussian_filter1d(r[path], 2)

def crank(x, rpm, lock):
    """Crank turns since the start at every sample, sharpened by the phase of the firing note itself."""
    t = np.arange(len(x)) / FS
    turns = np.cumsum(np.interp(t, np.arange(len(rpm)) / 50, rpm)) / 60 / FS
    for order, width in lock:
        z = x * np.exp(-2j * np.pi * order * turns)
        z = resample_poly(z, 1, 48)                    # 1000 a second is plenty for a slow drift
        z = gaussian_filter1d(z.real, width * 1000) + 1j * gaussian_filter1d(z.imag, width * 1000)
        drift = gaussian_filter1d(np.unwrap(np.angle(z)), 12) / (2 * np.pi * order)
        turns = turns + np.interp(t, np.arange(len(drift)) / 1000, drift)
    return np.maximum.accumulate(turns)

def heard(part):
    """Engine speed and crank turns of one part of the recording."""
    x, car, start = part
    rpm = follow(x, car, start)
    return rpm, crank(x, rpm, car.get("lock", SIXES))

def driven(rpm, start):
    """Where the throttle is open (the engine gains speed) and where it is shut (it loses speed), in seconds."""
    slope = np.gradient(gaussian_filter1d(rpm, 6), 0.02); out = {}
    for key, sel in (("on", (slope > 110) & (slope < 6000)), ("off", (slope < -50) & (slope > -4000))):
        edge = np.flatnonzero(np.diff(np.r_[0, sel.astype(int), 0]))
        out[key] = [(start + a / 50 + 0.06, start + b / 50 - 0.06) for a, b in zip(edge[::2], edge[1::2]) if b - a > 20]
    return out

def low(cycle, orders=24):
    """One cycle, only its low orders: what the lining up listens to."""
    s = np.fft.rfft(cycle); s[orders + 1:] = 0; s[0] = 0
    s /= np.sqrt(abs(s) + 1e-3 * abs(s).max())          # the quiet orders between the firing notes tell which cylinder is which
    return np.fft.irfft(s, len(cycle))

def shift_to(cycle, like):
    c = np.fft.irfft(np.fft.rfft(like) * np.conj(np.fft.rfft(cycle)), len(cycle))
    return int(c.argmax()), c.max() / (np.linalg.norm(cycle) * np.linalg.norm(like) + 1e-12)

def third_octaves(x, grid):
    s = np.concatenate([[0], np.cumsum(abs(np.fft.rfft(x * np.hanning(len(x)))) ** 2)]); f = np.fft.rfftfreq(len(x), 1 / FS)
    a, b = np.searchsorted(f, grid / 2 ** .33), np.searchsorted(f, grid * 2 ** .33)
    return 10 * np.log10((s[np.maximum(b, a + 1)] - s[a]) / np.maximum(b - a, 1) + 1e-12)

GRID = np.geomspace(50, 14000, 40)
def toned(x, want, limit=10):
    gain = want - third_octaves(x, GRID); gain = np.clip(gain - np.median(gain[8:30]), -limit, limit)
    s = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / FS)
    return np.fft.irfft(s * 10 ** (np.interp(np.clip(f, 50, 14000), GRID, gain) / 20), len(x))

def fft_size(n):
    """The next shorter length that transforms fast."""
    while next_fast_len(n) != n: n -= 1
    return n

def pick(y, at):
    """Values between samples."""
    k = np.clip(at.astype(int), 0, len(y) - 2); part = at - k
    return y[k] * (1 - part) + y[k + 1] * part

def smooth(y, width, block=240):
    """A wide gaussian filter, worked out on the means of short blocks: the same curve in a tenth of the time."""
    k = max(2, len(y) // block); edge = np.linspace(0, len(y), k + 1).astype(int)
    means = np.add.reduceat(y, edge[:-1]) / np.diff(edge)
    return np.interp(np.arange(len(y)), (edge[:-1] + edge[1:] - 1) / 2, gaussian_filter1d(means, width * k / len(y)))

def pieces(fine, turns, spans, want_rpm, reach):
    """Every stretch of the recording near this engine speed, re-timed so that it runs at exactly this speed."""
    out = []
    for a, b in spans:
        i0, i1 = int(a * FS), int(b * FS)
        local = np.gradient(turns[i0:i1:480], 0.01) * 60
        near = (local > want_rpm / reach) & (local < want_rpm * reach)
        edge = np.flatnonzero(np.diff(np.r_[0, near.astype(int), 0]))
        for s, e in zip(edge[::2], edge[1::2]):
            t0, t1 = turns[i0 + s * 480], turns[min(i0 + e * 480, i1) - 1]
            n = int((t1 - t0) / (want_rpm / 60) * FS)
            if (t1 - t0) / 2 < 5: continue               # fewer than five cycles
            n = fft_size(n)
            when = np.interp(t0 + np.arange(n) * want_rpm / 60 / FS, turns[i0:i1], np.arange(i0, i1))
            y = pick(fine, when * 4)
            if (abs(y) < 1e-5).mean() > 0.02: continue        # a hole in the sound track
            env = np.sqrt(smooth(y * y, FS * 0.12)) + 1e-6
            out.append((a, y / env))
    return out

def purity(y, cyc):
    """Share of the sound up to order 16 that sits on the engine's own half orders."""
    k = int(len(y) / cyc); s = abs(np.fft.rfft(pick(y, np.arange(k * 512) / 512 * cyc))) ** 2
    m = s[k // 2:32 * k]; at = np.arange(k // 2, 32 * k) / k
    return m[abs(at - np.round(at)) < 0.12].sum() / m.sum()

def build(fine, turns, spans, close, want_rpm, seed, clean=1.0, ref=None):
    rng = np.random.default_rng(seed)
    cyc = 120.0 / want_rpm * FS
    count = max(24, int(round(SECONDS * want_rpm / 120)))
    n = int(round(count * cyc)); cyc = n / count
    C = 720
    def mean_cycle(y):
        k = int(len(y) / cyc)
        return low(pick(y, np.arange(k * C) / C * cyc).reshape(k, C).mean(0))
    length = max(4, int(round(0.28 * FS / cyc)))        # cycles, plus one more for the fades
    near = [s for s in spans if any(a <= s[0] <= b for a, b in close)]
    for reach, use in [(r, near) for r in REACH[:3]] + [(r, spans) for r in REACH]:
        pool = pieces(fine, turns, use, 120.0 * FS / cyc, reach)
        if not pool: continue
        tone = np.median([third_octaves(y, GRID) for _, y in pool], 0)
        if ref is not None and use is spans and not any(p[0] in [n_[0] for n_ in near] for p in pool): tone = ref
        like = mean_cycle(max(pool, key=lambda p: len(p[1]))[1])
        cut = []                                         # pieces of a few cycles, all starting at the same crank angle
        for _, y in pool:
            y = toned(y, tone, 10 if ref is None else 16)
            lag, fit = shift_to(mean_cycle(y), like)
            first = (-lag / C) % 1.0                     # cycles into the stretch where the loop's own cycle begins
            k = int(len(y) / cyc - first) - 1
            size = min(length, k - 1)
            if size < 3 or fit < 0.35: continue
            for s in range(0, k - size, max(1, size // 2)): cut.append((first + s, size, y / y.std()))
        if clean < 1:
            good = [purity(y[int(s * cyc):int((s + n_) * cyc) + 2], cyc) for s, n_, y in cut]
            cut = [cut[i] for i in np.argsort(good)[::-1][:max(8, int(len(cut) * clean))]]
        if len(cut) >= 10: break
    if not pool or not cut: return None
    out = np.zeros(n); at = 0; last = -1; used = set()
    order = list(rng.permutation(len(cut)))
    while at < count:
        if not order: order = list(rng.permutation(len(cut)))
        p = order.pop(); start, size, y = cut[p]; used.add(p)
        size = min(size, count - at)
        fade = 1.0                                       # one cycle
        pos = np.arange(int(np.floor((at - fade / 2) * cyc)), int(np.ceil((at + size + fade / 2) * cyc)))
        c = pos / cyc - at                               # cycles from the start of this piece
        src = (c + start) * cyc
        g = np.clip((c + fade / 2) / fade, 0, 1) * np.clip((size + fade / 2 - c) / fade, 0, 1)
        g = np.where(g < 1, np.sin(g * np.pi / 2) ** 1.5, 1)    # between steady notes and noise
        ok = (src >= 0) & (src < len(y) - 1)
        np.add.at(out, pos[ok] % n, g[ok] * pick(y, src[ok]))
        at += size
    s = np.fft.rfft(out); f = np.fft.rfftfreq(n, 1 / FS); s[f < 30] = 0
    out = np.fft.irfft(s, n); out *= 0.16 / out.std()
    out = np.where(abs(out) > 0.6, np.sign(out) * (0.6 + 0.36 * np.tanh((abs(out) - 0.6) / 0.36)), out)
    own = low(pick(out, np.arange(count * C) / C * cyc).reshape(count, C).mean(0))
    return out, 120.0 * FS / cyc, count, own, len(used), len(pool), reach

def evened(loops):
    """The treble of loops that come from different microphones, brought close to that of their neighbours. The engine's own notes lie below it."""
    level = np.stack([third_octaves(y, GRID) - 10 * np.log10((y * y).mean()) for y in loops])
    want = gaussian_filter1d(level, 2.0, axis=0, mode="nearest") - level
    out = []
    for y, gain in zip(loops, np.clip(want, -16, 16) * np.clip(np.log2(GRID / 500), 0, 1)):
        s = np.fft.rfft(y); f = np.fft.rfftfreq(len(y), 1 / FS)
        z = np.fft.irfft(s * 10 ** (np.interp(np.clip(f, 50, 14000), GRID, gain) / 20), len(y))
        out.append(np.clip(z * 0.16 / z.std(), -0.96, 0.96))
    return out

def slower(x, count, by, firings=8):
    """The same engine turning slower: its firing pulses stay as they are and only come further apart."""
    old = len(x) / count / firings; new = old * by; keep = int(count / by); n = int(round(keep * firings * new)); out = np.zeros(n)
    width = int(old * 2.2); w = np.hanning(width)
    for i in range(keep * firings):
        a = int(round(i * old)) % len(x); b = int(round(i * new))
        np.add.at(out, np.arange(b, b + width) % n, w * np.take(x, np.arange(a, a + width), mode="wrap"))
    out *= 0.16 / out.std(); own = low(pick(out, np.arange(keep * 720) / 720 * (n / keep)).reshape(keep, 720).mean(0))
    return np.clip(out, -0.96, 0.96), 120.0 * FS / (n / keep), keep, own

def verify(x, count):
    s = abs(np.fft.rfft(x)); top = int(9 * 2 * count)
    order = s[:top].argmax() / count / 2
    seam = abs(x[0] - x[-1]) / np.percentile(abs(np.diff(x)), 99.9)
    comb = np.zeros(top, bool); comb[count::count] = True; near = np.convolve(comb, np.ones(3), "same") > 0
    clean = (s[:top][near] ** 2).sum() / (s[:top] ** 2).sum()       # share of the low sound that sits on whole half-orders
    return abs(order * 2 - round(order * 2)) < 0.02 and seam <= 1 and abs(x).max() < 0.99 and clean > 0.35, order, seam, clean

def start(path, car):
    global fine_, turns_, car_, ref_
    d = np.load(path); fine_, turns_, car_, ref_ = d["fine"], d["turns"], car, None
    if "join" in car:       # the tone of the first recording at high engine speed, for the pieces of the others
        got = [third_octaves(y, GRID) for f in (1.0, 1.15) for _, y in pieces(fine_, turns_, [s for s in car["on"] if any(a <= s[0] <= b for a, b in car["close"])], car["ref_rpm"] * f, 1.07)]
        ref_ = np.median(got, 0)

def job(a):
    key, i, rpm = a
    spans = car_[key]
    if rpm < 1900: spans = spans + car_["still"]
    if rpm < car_.get("either", 1500): spans = car_["on"] + car_["off"] + car_["still"]              # near idle the throttle hardly matters
    close = car_["close"] if key == "on" or not car_.get("prefer") else [(0, car_["join"])]
    if key == "off" and car_.get("coast"): close = [(car_["join"], 1e9)]
    return build(fine_, turns_, spans, close, rpm, 35 + i + (100 if key == "off" else 0), car_.get("clean", 1.0), ref_)

def turned(x, count, own, like):
    """The loop started a fraction of a cycle later, so that it is in step with another one."""
    lag, _ = shift_to(own, like)
    k = int(round(lag / 720 * len(x) / count))
    return np.roll(x, k), np.roll(own, lag)

if __name__ == "__main__":
    car, src, out = CARS[sys.argv[1]], *sys.argv[2:4]
    x = excerpts(src.split("+"), car) if car.get("long") else []
    for path in [] if x else src.split("+"):
        y, sr = sf.read(path); assert sr == FS
        x.append(y.mean(1) if y.ndim > 1 else y)
    use = car["use"] or [(0, len(x[0]) / FS)]
    for k, spans in enumerate(car.get("more", [])[:len(x) - 1]):
        first = sum(len(y) for y in x[:k + 1]) / FS
        car.setdefault("join", first)
        use = use + [(a + first, b + first) for a, b in spans]
    if "close" not in car: car["close"] = [(car["join"], 1e9) if car.get("prefer") else (0, len(x[0]) / FS)]
    x = np.concatenate(x)
    turns = np.zeros(len(x)); found = {"on": [], "off": []}
    with ProcessPoolExecutor(5) as e:
        for (a, b), (rpm, part) in zip(use, e.map(heard, [(x[int(a * FS):int(b * FS)], car, a) for a, b in use])):
            turns[int(a * FS):int(a * FS) + len(part)] = part
            for key, spans in driven(rpm, a).items(): found[key] += spans
    for key in found: car[key] = car[key] or found[key]
    os.makedirs(out, exist_ok=True)
    cache = os.path.join(tempfile.mkdtemp(), "crank.npz")
    np.savez(cache, turns=turns, fine=resample_poly(x, 4, 1).astype(np.float32))
    speeds = car.get("speeds")
    if speeds is None:
        all_ = np.geomspace(car["idle"], car["limit"], car["points"]); speeds = dict(on=all_, off=all_[:car["off_points"]])       # no coasting at the limit in the recordings
    jobs = [(key, i, rpm) for key in ("on", "off") for i, rpm in enumerate(speeds[key])]
    with ProcessPoolExecutor(5, initializer=start, initargs=(cache, car)) as e: got = dict(zip([j[:2] for j in jobs], e.map(job, jobs)))
    os.remove(cache); os.rmdir(os.path.dirname(cache))
    if car.get("long"):         # speeds without any usable stretch are made from the next higher one
        for key, i, rpm in jobs[::-1]:
            if got[key, i] is None and got.get((key, i + 1)):
                y, real, count, _, used, passes, reach = got[key, i + 1]; got[key, i] = (*slower(y, count, real / rpm, 4), used, passes, reach); print("made from the next", key, rpm)
    for key, i, rpm in jobs:
        if rpm in car.get("slowed", {}):
            k = speeds[key].index(car["slowed"][rpm]); y, real, count, _, used, passes, reach = got[key, k]
            got[key, i] = (*slower(y, count, real / rpm, 4 if car.get("long") else 8), used, passes, reach)
    if "join" in car:
        for key in ("on", "off"):
            ks = [j[:2] for j in jobs if j[0] == key and got[j[:2]] is not None]
            for k, y in zip(ks, evened([got[k][0] for k in ks])): got[k] = (y, *got[k][1:])
    info = {"recorded": True, "on": [], "off": []}; bad = 0; own = {}
    for key, i, rpm in jobs:
        if got[key, i] is None: print("FAIL", key, round(rpm), "nothing usable"); bad += 1; continue
        y, real, count, cycle, used, passes, reach = got[key, i]
        like = own.get(("on", i) if key == "off" else ("on", i - 1))
        if like is not None: y, cycle = turned(y, count, cycle, like)
        own[key, i] = cycle
        ok, order, seam, clean = verify(y, count); bad += not ok
        sf.write(f"{out}/{key}_{i}.wav", y, FS, subtype="PCM_16"); info[key].append(round(real, 3))
        print(f"{'ok  ' if ok else 'FAIL'} {key} {real:6.0f} rpm {len(y)/FS:4.1f}s  {used:3d} pieces from {passes:2d} stretches within {reach:.2f}  strongest order {order:.2f}  seam {seam:.2f}  on the note {clean:.2f}  peak {abs(y).max():.2f}")
    json.dump(info, open(f"{out}/loops.json", "w"))
    print("RESULT", "all loops good" if not bad else f"{bad} bad loops")
    sys.exit(bad > 0)
