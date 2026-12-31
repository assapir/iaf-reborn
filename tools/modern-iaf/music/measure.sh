#!/bin/sh
# Loudness (EBU R128), stats and waveform pictures of theme.mp3 and sting.mp3; the loop seam marked in theme.png.
# Fails if the limiter's gain moves more than 0.05 dB from one sample to the next (theme.py writes the largest step).
# sh measure.sh OUT   (OUT: the folder theme.py wrote; the pictures go there too)
set -e
cd "${1:?usage: measure.sh OUT}"
for f in theme sting; do
  W=1600; [ $f = theme ] && W=2000
  echo "== $f"
  ffmpeg -hide_banner -nostats -i $f.mp3 -af ebur128=peak=true -f null - 2>&1 | sed -n '/Summary/,$p' | grep -E "I:|LRA:|Peak:"
  ffmpeg -hide_banner -nostats -i $f.mp3 -af astats=measure_perchannel=none -f null - 2>&1 |
    grep -E "Peak level dB|RMS level dB|Crest factor|Flat factor|Number of samples" | sed 's/.*\] //'
  ffmpeg -v error -y -i $f.mp3 -filter_complex "showwavespic=s=${W:-1600}x300:split_channels=1:colors=#3a7bd5|#3a7bd5" \
    -frames:v 1 $f.png
done
for f in theme sting; do
  step=$(cat $f.gainstep)
  echo "$f: limiter's largest one-sample gain step $step dB"
  awk "BEGIN { exit !($step <= 0.05) }" || { echo "FAIL: the limiter's gain jumps"; exit 1; }
done
# Section marks on the theme (135 BPM, bar = 1.7778 s, 126 bars over 2000 px); the seam is both ends.
magick theme.png -fill none -stroke '#d04020' -strokewidth 3 -draw "line 1,0 1,300" -draw "line 1998,0 1998,300" \
  -stroke '#888888' -strokewidth 1 \
  -draw "line 127,0 127,300" -draw "line 381,0 381,300" -draw "line 635,0 635,300" -draw "line 889,0 889,300" \
  -draw "line 1016,0 1016,300" -draw "line 1270,0 1270,300" -draw "line 1524,0 1524,300" \
  -draw "line 1778,0 1778,300" -draw "line 1905,0 1905,300" \
  -stroke none -fill '#202020' -pointsize 15 \
  -annotate +6+18 "seam 0:00 (loop)" -annotate +1880+18 "seam 3:44" -annotate +30+290 "intro" \
  -annotate +131+290 "A 0:14" -annotate +385+290 "B 0:43" -annotate +639+290 "A' 1:11" \
  -annotate +893+290 "bridge 1:40" -annotate +1020+270 "calm 1:54" -annotate +1274+290 "A var. 2:22" \
  -annotate +1528+290 "build 2:51" -annotate +1782+290 "climax 3:19" -annotate +1909+270 "outro 3:33" theme.png
# Seam check: the RMS of the last and first 50 ms, and the sample step across the wrap.
python3 -I - <<'EOF'
import subprocess, numpy as np
raw = subprocess.run(["ffmpeg", "-v", "error", "-i", "theme.ogg", "-f", "f32le", "-ac", "2", "-"], capture_output=True).stdout
x = np.frombuffer(raw, "<f4").reshape(-1, 2)
n = 2400
rms = lambda a: 20 * np.log10(np.sqrt(np.mean(a ** 2)) + 1e-12)
print(f"seam: last 50 ms {rms(x[-n:]):.1f} dBFS, first 50 ms {rms(x[:n]):.1f} dBFS, "
      f"step across wrap {np.abs(x[0] - x[-1]).max():.4f}, largest step in the last 0.5 s {np.abs(np.diff(x[-24000:], axis=0)).max():.4f}")
EOF
