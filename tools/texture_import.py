"""Makes every surface scan compressed for the graphics card, with mipmaps. Run after new textures were imported once.
usage: texture_import.py <project_dir>"""
import sys, re, pathlib
root = pathlib.Path(sys.argv[1]); changed = 0
for f in [*root.glob("pbr_material/*/*.import"), *root.glob("assets/models/**/*.import"), *root.glob("assets/cars/**/*.import")]:
    s = f.read_text(encoding="utf-8")
    if 'importer="texture"' not in s: continue
    t = re.sub(r"compress/mode=\d", "compress/mode=2", s); t = t.replace("mipmaps/generate=false", "mipmaps/generate=true")
    t = re.sub(r"compress/normal_map=\d", "compress/normal_map=%d" % (1 if "normal" in f.name or "nor_gl" in f.name else 2), t)
    t = t.replace("detect_3d/compress_to=1", "detect_3d/compress_to=0")
    if t != s: f.write_text(t, encoding="utf-8", newline="\n"); changed += 1
print(changed, "import settings changed")
