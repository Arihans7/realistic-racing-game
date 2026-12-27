"""Fetches CC0 materials and skies from Poly Haven. usage: fetch_polyhaven.py <project_dir>"""
import sys, os, json, hashlib, urllib.request
from concurrent.futures import ThreadPoolExecutor
root = sys.argv[1]
TEXTURES = {"asphalt": "asphalt_02", "grass": "leafy_grass", "gravel": "gravel_floor", "mud": "brown_mud", "sand": "coast_sand_01", "concrete": "concrete_floor_worn_001"}
SKIES = {"day": "kloofendal_48d_partly_cloudy_puresky", "rain": "overcast_soil_puresky", "dust": "kloofendal_28d_misty_puresky"}
def get(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "asset-fetch"}), timeout=60).read()
def save(url, path, md5):
    if not os.path.exists(path):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        data = get(url)
        assert hashlib.md5(data).hexdigest() == md5, path
        open(path, "wb").write(data)
    return path
jobs = []
def texture(item):
    name, slug = item
    try: f = json.loads(get(f"https://api.polyhaven.com/files/{slug}"))
    except Exception as e: return print("missing", slug, e)
    for key, short in (("Diffuse", "color"), ("nor_gl", "normal"), ("arm", "arm")):
        j = f[key]["2k"]["jpg"]; jobs.append((j["url"], f"{root}/pbr_material/{name}/{name}_{short}.jpg", j["md5"]))
def sky(item):
    f = json.loads(get(f"https://api.polyhaven.com/files/{item[1]}"))["hdri"]["4k"]["hdr"]
    jobs.append((f["url"], f"{root}/hdri_sky/{item[0]}.hdr", f["md5"]))
with ThreadPoolExecutor(6) as p:
    list(p.map(texture, TEXTURES.items())); list(p.map(sky, SKIES.items()))
    for r in p.map(lambda j: save(*j), jobs): print(os.path.getsize(r) // 1024, "KB", os.path.relpath(r, root))
