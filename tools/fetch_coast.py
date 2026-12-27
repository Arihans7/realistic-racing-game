"""Fetches the CC0 scans for the Coast map from Poly Haven. usage: fetch_coast.py <sources_dir>
Models are far too dense for a game; tools/prepare_props.py reduces them."""
import sys, os, json, time, hashlib, urllib.request
from concurrent.futures import ThreadPoolExecutor
root = sys.argv[1]
MODELS = """coastal_cliff_01 coastal_cliff_02 coast_rocks_03 namaqualand_cliff_02 namaqualand_boulder_02 namaqualand_boulder_03
namaqualand_boulder_04 rock_face_01 shrub_02 shrub_03 shrub_04 wild_rooibos_bush searsia_lucida grass_medium_01 grass_medium_02
island_tree_01 island_tree_02 concrete_road_barrier street_lamp_01""".split()
TEXTURES = ["cliff_side", "aerial_grass_rock", "coast_sand_rocks_02", "asphalt_track", "concrete_wall_004", "damp_beach_sand"]
SKIES = ["qwantani_sunset_puresky", "belfast_sunset_puresky", "industrial_sunset_02_puresky"]
def get(url, tries=5):
    for n in range(tries):   # the server drops a connection now and then
        try: return urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "asset-fetch"}), timeout=120).read()
        except OSError:
            if n == tries - 1: raise
            time.sleep(2 ** n)
def files(slug): return json.loads(get("https://api.polyhaven.com/files/" + slug))
def save(job):
    url, path, md5 = job
    if not (os.path.exists(path) and hashlib.md5(open(path, "rb").read()).hexdigest() == md5):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        data = get(url)
        assert hashlib.md5(data).hexdigest() == md5, "damaged download " + path
        open(path, "wb").write(data)
    return os.path.getsize(path)
def model(slug):
    g = files(slug)["gltf"]["2k"]["gltf"]
    base = os.path.join(root, "models", slug)
    out = [(g["url"], os.path.join(base, slug + ".gltf"), g["md5"])]
    for rel, f in g["include"].items():
        path = os.path.normpath(os.path.join(base, rel))
        assert path.startswith(os.path.normpath(base) + os.sep), rel
        out.append((f["url"], path, f["md5"]))
    return out
def texture(slug):
    f = files(slug)
    return [(f[k]["2k"]["jpg"]["url"], os.path.join(root, "textures", slug, f"{slug}_{s}.jpg"), f[k]["2k"]["jpg"]["md5"]) for k, s in (("Diffuse", "color"), ("nor_gl", "normal"), ("arm", "arm"))]
CUTOUTS = {"shrub_02": ["Alpha"], "wild_rooibos_bush": ["Alpha"], "searsia_lucida": ["Alpha"], "grass_medium_01": ["Alpha", "dry_diff"],
           "grass_medium_02": ["Alpha", "dry_diff"], "island_tree_01": ["leaves_alpha"], "island_tree_02": ["leaves_alpha"]}
def cutout(slug):
    f = files(slug)
    return [(f[k]["2k"]["jpg"]["url"], os.path.join(root, "cutouts", f"{slug}_{k.lower()}.jpg"), f[k]["2k"]["jpg"]["md5"]) for k in CUTOUTS[slug]]
def sky(slug):
    f = files(slug)["hdri"]["4k"]["hdr"]
    return [(f["url"], os.path.join(root, "skies", slug + ".hdr"), f["md5"])]
with ThreadPoolExecutor(8) as p:
    jobs = [j for lst in list(p.map(model, MODELS)) + list(p.map(texture, TEXTURES)) + list(p.map(sky, SKIES)) + list(p.map(cutout, CUTOUTS)) for j in lst]
    total = sum(p.map(save, jobs))
print(len(jobs), "files", total // 1000000, "MB")
