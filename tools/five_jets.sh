#!/usr/bin/env bash
# The five jets' outside pictures (Twitter, the site), rendered and graded: tools/five_jets.sh OUT_DIR [name-regex]
# The scenes (poses, camera, date and hour, clouds, each picture's file, size and grade) are
# modern-iaf/tests/five_jets_scenes.json, drawn by modern-iaf/tests/_five_jets_shot.gd at 5760x3240 and scaled down.
# The grade is [exposure, red, blue] and a mild contrast curve. Needs ImageMagick and a built game library.
set -euo pipefail
out=$(realpath -m "${1:?usage: tools/five_jets.sh OUT_DIR [name-regex]}")
cd "$(dirname "$0")/.."
mkdir -p "$out"
tmp=$(mktemp -d "$out/.render.XXXXXX") # beside the output: the full-size PNGs overfill a small /tmp
trap 'rm -rf "$tmp"' EXIT
python3 -I - "${2:-.}" > "$tmp/scenes.json" <<'PY'
import json, re, sys
print(json.dumps([s for s in json.load(open("modern-iaf/tests/five_jets_scenes.json")) if re.search(sys.argv[1], s["name"])]))
PY
flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SCENES="$tmp/scenes.json" \
	SHOT_DIR="$tmp" -- --log-file "$tmp/godot.log" --audio-driver Dummy --resolution 5760x3240 --fixed-fps 30 \
	--path modern-iaf -s ../modern-iaf/tests/_five_jets_shot.gd > "$tmp/run.txt" 2>&1 || true
grep -E "^SCENE|FAIL|RESULT|SCRIPT ERROR" "$tmp/run.txt" || true
grep -q "RESULT PASS" "$tmp/run.txt" && ! grep -q "SCRIPT ERROR" "$tmp/run.txt" || { tail -20 "$tmp/run.txt"; exit 1; }
python3 -I - "$tmp/scenes.json" <<'PY' | while read -r png file size e r b; do
import json, sys
for s in json.load(open(sys.argv[1])):
    for v in s["views"]:
        print(f'{s["name"]}_{v["name"]}.png', v["file"], v["size"], *v["grade"])
PY
	magick "$tmp/$png" -filter Lanczos -resize "$size^" -gravity center -extent "$size" -evaluate multiply "$e" \
		-channel R -evaluate multiply "$r" -channel B -evaluate multiply "$b" +channel \
		-sigmoidal-contrast 2.5x45% -modulate 100,106 -quality 93 "$out/$file"
	ls -l "$out/$file"
done
