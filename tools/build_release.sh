#!/bin/bash
# Makes the Windows build and its zip outside OneDrive, then writes the zip's size and checksum into website/index.html.
# Publishes nothing. Needs the export template in %APPDATA%/Godot/export_templates/4.8.stable.
cd "$(dirname "$0")/.." || exit 1
G=/c/Users/VICTUS/godot-4.8; O="$G/builds/RealisticRacingGame"; mkdir -p "$O"
"$G/Godot_v4.8-stable_win64_console.exe" --headless --path . --export-release Windows "$(cygpath -m "$O")/RealisticRacingGame.exe" 2>&1 | grep -iE "error|warning"
[ "${PIPESTATUS[0]}" = 0 ] || { echo "export failed"; exit 1; }
cp CREDITS.md website/credits.txt
cp website/credits.txt website/godot-licences.txt "$O/"
"$G/pytools/Scripts/python.exe" - "$(cygpath -m "$O")" <<'PY'
import hashlib, os, re, sys, zipfile
d = sys.argv[1]; z = d + "-Windows.zip"
names = ["RealisticRacingGame.exe", "RealisticRacingGame.pck", "credits.txt", "godot-licences.txt"]
with zipfile.ZipFile(z, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as f:
    for n in names: f.write(f"{d}/{n}", "RealisticRacingGame/" + n)
with zipfile.ZipFile(z) as f: assert f.testzip() is None, "the zip is damaged"
with open(z, "rb") as f: sha = hashlib.file_digest(f, "sha256").hexdigest()
mb = lambda b: f"{round(b / 1048576)} MB"
size, full = mb(os.path.getsize(z)), mb(sum(os.path.getsize(f"{d}/{n}") for n in names))
p = "website/index.html"; s = open(p, encoding="utf8").read()
s, a = re.subn(r'(<p class="size">).*?(</p>)', rf"\g<1>Zip file, {size}. Unpacked it takes {full}.\2", s)
s, b = re.subn(r"<code>.*?</code>", f"<code>{sha}</code>", s)
assert a == b == 1, "the page has changed: size or checksum not found"
open(p, "w", encoding="utf8", newline="\n").write(s)
print(z, size, "unpacked", full, sha)
PY
