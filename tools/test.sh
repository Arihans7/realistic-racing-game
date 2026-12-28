#!/bin/bash
# Runs every headless suite in parallel (or the ones named), prints a summary. Slowest suites start first.
cd "$(dirname "$0")/.."
G=/c/Users/VICTUS/godot-4.8/Godot_v4.8-stable_win64_console.exe
L="${TMPDIR:-/tmp}/rrg"; mkdir -p "$L"
SUITES=("$@")
[ ${#SUITES[@]} -eq 0 ] && SUITES=(six "car offroad speed" "car rally speed" "car gt speed" "car supercar speed" "car offroad handling" "car rally handling" "car gt handling" "car supercar handling" "game rest" "game supercar" "game gt" "game rally" "game offroad" "powertrain supercar" "powertrain gt" "powertrain rally" "powertrain offroad" "powertrain rest" tire components "coast_drive ground" "coast_drive drive" "coast_drive edges" "coast_drive rescue" coast_layout ocean light "weather table" "weather change" "weather maps" "weather grip" "weather air" "weather road" "weather screen" "weather sea" "weather sound" "weather game" "weather wash" "weather sky" scatter roadside shore pool "soak drive" "soak effects" panel sound camera "burnout gt" "burnout supercar" "burnout rally" "burnout offroad" "burnout game" "car_model supercar" "car_model gt" "car_model rally" "car_model offroad" "traffic models" "traffic alike" "traffic driver" "traffic road" "traffic game" "traffic crash" "traffic near" "traffic round_wreck" "traffic round_player" "traffic closed" "traffic life" "bike s1000rr speed" "bike s1000rr brake" "bike s1000rr lean" "bike s1000rr feel" "bike s1000rr tricks" "bike s1000rr fall" "bike s1000rr coast" "bike ninja speed" "bike ninja brake" "bike ninja lean" "bike ninja feel" "bike ninja tricks" "bike ninja fall" "bike ninja coast" "bike_model s1000rr" "bike_model ninja" "game s1000rr" "game ninja")
# the import step is only needed when a project file changed since the last one
if [ ! -f "$L/imported" ] || [ -n "$(find . -path ./.godot -prune -o -type f -newer "$L/imported" -print -quit)" ]; then
  touch "$L/importing"
  timeout 100 $G --headless --path . --import > "$L/import.log" 2>&1
  grep -E "SCRIPT ERROR|Parse Error" "$L/import.log" || mv "$L/importing" "$L/imported"
fi
for s in "${SUITES[@]}"; do
  f="$L/${s// /_}.log"
  ( A=$SECONDS; timeout 110 $G --headless --fixed-fps 120 --path . -s tests/run_tests.gd -- $s > "$f" 2>&1; echo "TIME $((SECONDS-A))s" >> "$f" ) &
  while [ "$(jobs -rp | wc -l)" -ge 6 ]; do sleep 0.1; done   # at most 6 at once, as the plan says
done; wait
for s in "${SUITES[@]}"; do
  f="$L/${s// /_}.log"
  grep -E "FAIL|ERROR|at: " "$f" | grep -vE "resources still in use|core/object/object.cpp|core/io/resource.cpp|push_warning|jolt_job_system" | head -${LINES_MAX:-14}
  echo "$(grep RESULT "$f" || echo "NO RESULT: $s")  $(grep TIME "$f")"
done
