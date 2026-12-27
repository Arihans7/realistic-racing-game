#!/bin/bash
# Screenshots round a map joined into one sheet: tools/tour.sh <out_dir> <map> name=offset[,right,up,look_right,look_up,fov] ...
cd "$(dirname "$0")/.."; O="$1"; M="$2"; shift 2
timeout 80 /c/Users/VICTUS/godot-4.8/Godot_v4.8-stable_win64_console.exe --path . --resolution 1920x1080 --windowed -s tests/tour.gd -- "$O" "$M" "$@" 2>&1 | tail -n +4 | head -20
/c/Users/VICTUS/godot-4.8/pytools/Scripts/python.exe - "$O" "$@" <<'PY'
import sys
from PIL import Image
d = sys.argv[1]; n = [a.split("=")[0] for a in sys.argv[2:]]
s = Image.new("RGB", (1920, 540 * ((len(n) + 1) // 2)))
for i, k in enumerate(n): s.paste(Image.open(f"{d}/{k}.jpg").resize((960, 540), Image.LANCZOS), (i % 2 * 960, i // 2 * 540))
s.save(f"{d}/sheet.jpg", quality=88)
PY
