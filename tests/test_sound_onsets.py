"""Every one-shot sound of Modern IAF starts at its file's start (modern-iaf/docs/sound.md §1 "Onset"): the clip of each
`once` row of soundprop.json has its onset (tools/modern-iaf/sounds.py `onset`) at most ONSET_MAX into the file.
Needs ffmpeg, numpy and scipy (as sounds.py): python3 -I tests/test_sound_onsets.py"""
import json
import pathlib
import runpy
import shutil
import sys

root = pathlib.Path(__file__).resolve().parent.parent
try:
    snd = runpy.run_path(str(root / "tools/modern-iaf/sounds.py"), run_name="sounds")
except ImportError as e:
    sys.exit(print(f"sound onsets: skipped ({e})"))
if not shutil.which("ffmpeg"):
    sys.exit(print("sound onsets: skipped (no ffmpeg)"))
data = root / "modern-iaf/data/sounds"
rows = json.loads((data / "soundprop.json").read_text())["rows"]
# Out: the speech clips (their radio chain opens with its key click) and the light-off's designed 0.3 s swell.
files = sorted({r["file"] for r in rows if r["play"] == "once" and not r["file"].startswith("voc_")} - {"sfx_ab_light.ogg"})
late = []
for f in files:
    ms = 1000 * snd["onset"](snd["decode"](str(data / f))) / snd["SR"]
    if ms > 1000 * snd["ONSET_MAX"]:
        late.append(f"{f} {ms:.0f} ms")
assert not late, "onset late: " + ", ".join(late)
print(f"sound onsets: ok ({len(files)} clips)")
