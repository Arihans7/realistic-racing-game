"""Shapes the Coast island around the road. usage: bake_coast.py <lap.json> <out_dir> [preview.jpg]
Output, all 2048 x 2048 at 2 m: height.gz (float32, in units of 2 m so the physics shape scales evenly), ground.gz (RGBA8: rock, sand, near road, hollow), normal.gz (RGBA8),
blocks.json (lowest and highest point of each 256 m block), roof.gz (float32: hill surface over the tunnel, 2 m x 2 m strip)."""
import sys, json, gzip, os
import numpy as np
from scipy import ndimage as nd, sparse
from concurrent.futures import ThreadPoolExecutor
from scipy.interpolate import splprep, splev
from scipy.spatial import cKDTree
N, CELL, X0, Z0 = 2048, 2.0, -1500.0, -3400.0
lap = json.load(open(sys.argv[1])); out = sys.argv[2]; os.makedirs(out, exist_ok=True)
rng = np.random.default_rng(lap["seed"])
road = np.array(lap["road"]); xs = X0 + np.arange(N) * CELL; zs = Z0 + np.arange(N) * CELL
X, Z = np.meshgrid(xs, zs)
def smooth(a, b, v): t = np.clip((v - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def value_noise(size_m):
    n = int(N * CELL / size_m) + 5
    g = rng.standard_normal((n, n)).astype(np.float32)
    c = np.arange(N) * CELL / size_m; i = c.astype(int); t = (c - i).astype(np.float32)
    w = np.stack([(1 - t) ** 3, 3 * t ** 3 - 6 * t ** 2 + 4, -3 * t ** 3 + 3 * t ** 2 + 3 * t + 1, t ** 3], 1) / 6 * 1.45
    W = sparse.csr_matrix((w.ravel(), (np.repeat(np.arange(N), 4), (i[:, None] + np.arange(4)).ravel())), shape=(N, n), dtype=np.float32)
    return W @ (W @ g.T).T   # cubic in both directions, each direction on its own is far quicker
def fractal(size_m, octaves, gain=0.5, ridged=False):
    out_, amp, total = 0.0, 1.0, 0.0
    for o in range(octaves):
        v = value_noise(size_m / 2 ** o)
        if ridged: v = 1 - np.abs(v) * 1.2
        out_ = out_ + v * amp; total += amp; amp *= gain
    return out_ / total
# shore: smooth closed line, roughened
s = np.array(lap["shore"]); s = np.vstack([s, s[:1]])
tck, _ = splprep(s.T, s=0, per=True); u = np.linspace(0, 1, 6000); sx, sz = splev(u, tck)
from PIL import Image, ImageDraw
im = Image.new("L", (N, N)); ImageDraw.Draw(im).polygon([((a - X0) / CELL, (b - Z0) / CELL) for a, b in zip(sx, sz)], fill=1)
land = np.array(im).astype(bool)
d = (nd.distance_transform_edt(land) - nd.distance_transform_edt(~land)).astype(np.float32) * CELL
# nearest piece of road
tree = cKDTree(road[:, :2]); q = np.stack([X.ravel(), Z.ravel()], 1)
dist, idx = tree.query(q, distance_upper_bound=700, workers=-1)
far = idx >= len(road); idx[far] = 0; dist[far] = 700
dist = dist.reshape(N, N).astype(np.float32); idx = idx.reshape(N, N); r = road[idx]
side = (X - r[..., 0]) * -r[..., 4] + (Z - r[..., 1]) * r[..., 3]      # + is right of the road
road_h = (r[..., 2] - np.clip(side, -9, 9) * r[..., 5]).astype(np.float32)
# ground height that follows the road loosely, then hills away from it
k = 8; n = N // k; w = np.zeros((n, n)); wh = np.zeros((n, n))
gi = ((road[:, 1] - Z0) / CELL / k).astype(int); gj = ((road[:, 0] - X0) / CELL / k).astype(int)
np.add.at(w, (gi, gj), 1); np.add.at(wh, (gi, gj), road[:, 2])
base = 0; tot = 1e-12
for sigma, weight in ((4, 1), (12, 0.05), (45, 0.002), (140, 0.0001)):
    a = nd.gaussian_filter(w, sigma) * weight * sigma ** 2; base = base + nd.gaussian_filter(wh, sigma) * weight * sigma ** 2; tot = tot + a
base = nd.zoom(base / tot, k, order=1).astype(np.float32)
inner = smooth(120, 900, X)
beach = 1 - smooth(560 - 700 * inner, 800 - 700 * inner, -Z)   # low shore in the south
rough = fractal(320, 7); ridge = fractal(620, 6, ridged=True)
warp = fractal(90, 4) * 16 * (1 - 0.75 * beach); d2 = d + np.clip(warp, -24, 24) * smooth(12, 40, dist)
away = smooth(15, 260, dist)
hills = away * (rough * 14 + 6) + smooth(120, 900, dist) * (np.logaddexp(0, ridge * 3) / 3 * 150 + 15 + fractal(210, 5) * 22) * smooth(-150, 600, X) 
hills *= (1 - 0.7 * beach * smooth(500, 200, dist))
inland = base + hills + smooth(9, 60, dist) * fractal(45, 5) * 2.2
# headland: a hill for the tunnel to go through
t0, t1 = lap["tunnel"]; mid = road[int((t0 + t1) / 2)]
gx, gz = X - (mid[0] - 40), Z - mid[1]
inland = inland + 44 * np.exp(-(gx / 190) ** 4 - (gz / 118) ** 4) * (1 + 0.18 * rough)
# shore profiles
cliff = smooth(-3, 17, d2) ; sea = -3 - 13 * smooth(0, 160, -d2) - 40 * smooth(100, 700, -d2)
rocky = np.where(d2 > -3, inland * cliff + sea * (1 - cliff), sea)
dune = np.where(d2 > 0, 0.055 * d2 + 0.9 * smooth(18, 45, d2) * (1 + 0.6 * fractal(28, 3)), 0.05 * d2)
dune = np.maximum(dune, -14 - 40 * smooth(300, 800, -d2))
soft = dune + (inland - dune) * smooth(55, 170, d2)
ground = (rocky * (1 - beach) + soft * beach).astype(np.float32)
# layered rock on steep faces
gy, gx2 = np.gradient(ground, CELL); steep = np.hypot(gx2, gy)
ground += smooth(0.7, 1.6, steep) * (np.sin(ground * 1.35 + rough * 5) * 1.0 + fractal(14, 3) * 1.6)
natural = ground.copy()
# cut and fill to the road
edge = lap["verge"]
in_tunnel = (idx > t0) & (idx < t1) & (dist < 40)
gap = np.abs(natural - road_h)
width = np.clip(gap * 0.95, 7, 60)
seaward = (side < 0) & (idx > 700) & (idx < 2650)
width = np.where(seaward, np.clip(gap * 0.5, 7, 26), width)
blend = smooth(0, 1, (dist - edge) / width)
blend = np.where(in_tunnel, smooth(edge + 1.0, edge + 4.5, dist), blend)
under = road_h - 0.62 + 0.22 * smooth(edge - 2.5, edge, dist)
ground = np.where(far.reshape(N, N), natural, under * (1 - blend) + natural * blend).astype(np.float32)
ground = np.round(ground * 256) / 256
# hill surface above the tunnel: rows every 2 m along, columns -18..18 m across
along = np.arange(int(t0) - 6, int(t1) + 7, 2); across = np.arange(-18, 18.1, 2)
rr = road[along]; px = rr[:, None, 0] + across[None] * -rr[:, None, 4]; pz = rr[:, None, 1] + across[None] * rr[:, None, 3]
roof = nd.map_coordinates(natural, [(pz - Z0) / CELL, (px - X0) / CELL], order=1).astype(np.float32)
roof = np.maximum(roof, rr[:, None, 2] + 8.6)
# ground kinds
gy, gx2 = np.gradient(ground, CELL); slope = np.hypot(gx2, gy)
rock = smooth(0.55, 1.05, slope + rough * 0.12) 
sand = smooth(5.2, 2.6, ground + fractal(35, 3) * 0.7) * np.clip(beach * 1.4 + smooth(1.0, -1.0, ground), 0, 1) * (1 - rock)
sand = np.maximum(sand, beach * smooth(30, 18, dist) * smooth(-30, -10, -np.abs(np.where(idx < 3000, idx, idx - len(road)) - 250) + 330) * (side < 0))
near = smooth(26, 9, dist)
hollow = np.clip(0.5 + (nd.gaussian_filter(ground, 6) - ground) * 0.12, 0, 1)
rgba = np.stack([rock, sand, near, hollow], -1); rgba = (np.clip(rgba, 0, 1) * 255 + 0.5).astype(np.uint8)
nx, nz = -gx2, -gy; l = np.sqrt(nx * nx + nz * nz + 1)
normal = np.stack([nx / l, nz / l, 1 / l, np.ones_like(l)], -1); normal = (np.clip(normal * 0.5 + 0.5, 0, 1) * 255 + 0.5).astype(np.uint8)
def save(item): gzip.open(os.path.join(out, item[0]), "wb", 5).write(item[1].tobytes())
with ThreadPoolExecutor(4) as pool: list(pool.map(save, [("height.gz", (ground / 2).astype("<f4")), ("ground.gz", rgba), ("normal.gz", normal), ("roof.gz", roof.astype("<f4"))]))
B = 128; pad = np.pad(ground, ((0, 1), (0, 1)), mode="edge")
json.dump({"lowest": [[float(pad[i*B:i*B+B+1, j*B:j*B+B+1].min()) for j in range(N//B)] for i in range(N//B)],
           "highest": [[float(pad[i*B:i*B+B+1, j*B:j*B+B+1].max()) for j in range(N//B)] for i in range(N//B)],
           "roof": list(roof.shape)}, open(os.path.join(out, "blocks.json"), "w"))
print("height %.1f..%.1f" % (ground.min(), ground.max()), {f: os.path.getsize(os.path.join(out, f)) // 1024 for f in os.listdir(out)})
if len(sys.argv) > 3:
    sun = np.clip((nx * -0.6 + nz * -0.2 + 0.6) / l, 0, 1)
    col = np.array([0.32, 0.36, 0.2]) * (1 - rock[..., None]) + np.array([0.45, 0.42, 0.38]) * rock[..., None]
    col = col * (1 - sand[..., None]) + np.array([0.8, 0.7, 0.5]) * sand[..., None]
    col = np.where(ground[..., None] < 0, np.array([0.1, 0.25, 0.35]), col * (0.35 + sun[..., None])); col[dist < 6] = [0.05, 0.05, 0.05]
    Image.fromarray((np.clip(col, 0, 1) * 255).astype(np.uint8)).crop((400, 300, 1950, 2000)).save(sys.argv[3])
