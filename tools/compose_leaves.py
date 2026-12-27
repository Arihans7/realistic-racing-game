"""Joins leaf colour and cut-out mask into one picture and drops what the game does not use.
usage: compose_leaves.py <polyhaven_sources> <project_dir>"""
import sys, os
import numpy as np
from PIL import Image
from scipy import ndimage as nd
from concurrent.futures import ThreadPoolExecutor
src, root = sys.argv[1:]; out = os.path.join(root, "assets", "models")
JOBS = {"shrub_02": ("diff", "alpha"), "wild_rooibos_bush": ("diff", "alpha"), "searsia_lucida": ("diff", "alpha"), "grass_medium_01": ("dry", "alpha"),
        "grass_medium_02": ("mix", "alpha"), "island_tree_01": ("leaves_diff", "leaves_alpha"), "island_tree_02": ("leaves_diff", "leaves_alpha")}
def one(item):
    n, (kind, mask) = item; cut = os.path.join(src, "cutouts", n)
    rgb = lambda p: np.asarray(Image.open(p).convert("RGB")).astype(np.float32)
    base = os.path.join(src, "models", n, "textures", f"{n}_{'leaves_' if kind.startswith('leaves') else ''}diff_2k.jpg")
    c = rgb(cut + "_dry_diff.jpg") if kind == "dry" else rgb(base)
    if kind == "mix": c = c * 0.55 + rgb(cut + "_dry_diff.jpg") * 0.45
    a = np.asarray(Image.open(f"{cut}_{mask}.jpg").convert("L"))
    near = nd.distance_transform_edt(a < 128, return_distances=False, return_indices=True)   # leaf colour runs on under the mask edge
    c = c[near[0], near[1]]
    im = Image.fromarray(np.dstack([c, a]).astype(np.uint8), "RGBA")
    im.resize((1024, 1024) if n.startswith("grass") else im.size, Image.LANCZOS).save(os.path.join(out, n, n + "_leaf.png"), compress_level=4)
    for f in os.listdir(os.path.join(out, n)):   # leaves share one material; wood keeps its own
        p = os.path.join(out, n, f); tree = n.startswith("island")
        if not f.endswith(".jpg"): continue
        if ("leaves" in f and "nor_gl" not in f) or (not tree and "nor_gl" not in f and n != "searsia_lucida"): os.remove(p)
        elif Image.open(p).size[0] > 1024: Image.open(p).resize((1024, 1024), Image.LANCZOS).save(p, quality=92)
    return n
with ThreadPoolExecutor(7) as p: print(*p.map(one, JOBS.items()))
