#!/usr/bin/env bash
# Runs modern-iaf/tests/_training_sweep.gd once per jet and lesson, JOBS at a time, headless; one log each in OUT, then
# each run's SWEEP line and its script errors / engine errors. Usage:
#   tools/training_sweep.sh OUT_DIR [jet:lesson[:lang] …]   (lang: en or he, default en; no runs: every lesson of
#   the built phases in the three jets)
# Env: SWEEP_SECONDS (the route's time on the autopilot, default 1800), JOBS (default 2).
set -uo pipefail
cd "$(dirname "$0")/.."
out=${1:?out dir}; shift
mkdir -p "$out"
runs=("$@")
if [[ ${#runs[@]} -eq 0 ]]; then
	for jet in f16d f16i f35i; do
		for k in $(python3 -I -c 'import json,sys
for p in json.load(open("modern-iaf/data/training/course.json"))["phases"]:
    try: open("modern-iaf/data/training/lessons/%s.json" % p["id"])
    except OSError: continue
    for l in p["lessons"]: print("%s.%s" % (p["id"], l["id"]))'); do runs+=("$jet:$k"); done
	done
fi
printf '%s\n' "${runs[@]}" | xargs -P "${JOBS:-2}" -I{} sh -c \
	'r={}; x=${r#*:}; l=${x%%:*}; g=en; [ "$x" = "$l" ] || g=${x#*:}; SWEEP_JET=${r%%:*} SWEEP_LESSONS=$l SWEEP_LANG=$g IAF_DEFAULT_SETTINGS=1 timeout 1800 godot --log-file "$0/$r.godot.log" --headless --audio-driver Dummy --path modern-iaf -s ../modern-iaf/tests/_training_sweep.gd >"$0/$r.log" 2>&1; echo "exit $?" >>"$0/$r.log"' "$out"
for r in "${runs[@]}"; do
	f="$out/$r.log"
	grep -h -E '^SWEEP' "$f" || echo "SWEEP $r: no result ($(tail -1 "$f"))"
	grep -h -E 'SCRIPT ERROR|^ERROR|^WARNING|^FAIL' "$f" | grep -v -E 'resources still in use|ObjectDB instances were leaked' | sort | uniq -c | sed 's/^/    /'
done
true
