#!/bin/bash
# Rebuilds props from the scans, four Blenders at a time. usage: tools/build_props.sh <models_dir> [name ...]
B="/c/Program Files/Blender Foundation/Blender 5.2/blender.exe"; SRC=$1; shift
O="$(cygpath -m "$PWD")/assets/models"
[ $# -eq 0 ] && set -- island_tree_01 island_tree_02 searsia_lucida namaqualand_boulder_02 namaqualand_boulder_03 namaqualand_boulder_04 shrub_02 wild_rooibos_bush grass_medium_01 grass_medium_02
printf '%s\n' "$@" | xargs -P 4 -I{} "$B" -b --factory-startup -P tools/prepare_props.py -- "$SRC" "$O" {} 2>&1 | grep -E "^PROP|^PART|Error|line [0-9]"
