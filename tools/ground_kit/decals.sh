#!/usr/bin/env bash
# The ground equipment's decals (tools/ground_kit/equipment.py): one 1024 px sheet, drawn here with ImageMagick; no
# lettering of a real unit. Each decal's cell (x y w h, px from the top left) is in equipment.py DECALS.
#   tools/ground_kit/decals.sh <out.png>
set -euo pipefail
out=$1
f=$(fc-match -f '%{file}' 'Liberation Sans Narrow:bold')
red='#b3201c'; white='#e8e6df'; black='#15150f'
gauge() { # cx cy r
	echo "circle $1,$2 $(($1 + $3)),$2"
}
args=(-size 1024x1024 xc:none -font "$f")
# UN 1863 (aviation turbine fuel) placard, 0 0 160 160.
args+=(-fill "$white" -draw 'polygon 80,2 158,80 80,158 2,80' -fill "$red" -draw 'polygon 80,8 152,80 80,152 8,80'
	-fill "$white" -draw 'rectangle 30,64 130,98' -fill "$black" -pointsize 38 -gravity NorthWest -annotate +43+62 '1863'
	-fill "$white" -pointsize 30 -annotate +73+108 '3'
	-draw 'polygon 80,20 92,38 88,56 72,56 66,42 76,44')
# The tank's words, 170 0 420 200.
args+=(-fill "$red" -pointsize 58 -annotate +180+4 'JET FUEL  A-1' -pointsize 40 -annotate +180+72 'FLAMMABLE'
	-annotate +180+128 'NO SMOKING WITHIN 15m')
# The generator's upper panel, 600 0 240 200, and lower panel, 850 0 170 100.
args+=(-fill '#4c5358' -draw 'rectangle 600,0 839,199' -fill "$white")
for x in 640 700 760; do args+=(-draw "$(gauge $x 50 25)"); done
args+=(-fill "$black" -draw 'rectangle 795,22 830,95' -strokewidth 3 -stroke "$black" -draw 'line 640,50 628,34'
	-draw 'line 700,50 706,30' -draw 'line 760,50 776,38' -stroke none)
for x in 620 645 670 695 720 745 770; do args+=(-draw "$(gauge $x 142 7)"); done
args+=(-fill '#c8c8c0' -draw 'rectangle 612,158 815,164' -fill '#3d85b0' -draw "$(gauge 806 138 8)")
args+=(-fill '#3a3f42' -draw 'rectangle 850,0 1019,99' -fill "$black")
for x in 872 902 932 962 992; do args+=(-fill "$white" -draw "$(gauge $x 26 13)" -fill "$black" -draw "$(gauge $x 26 10)"); done
args+=(-fill "$red" -draw 'rectangle 856,46 1014,66' -fill '#d8b21c' -draw 'rectangle 876,72 910,94' -fill "$black")
for x in 926 944 962; do args+=(-draw "$(gauge $x 83 6)"); done
# An instruction plate, 850 110 80 100; a red warning, 940 110 84 60.
args+=(-fill "$black" -draw 'rectangle 850,110 929,209' -fill '#8d8d86')
for y in 122 130 142 150 158 170 178 186 194; do args+=(-draw "rectangle 858,$y $((900 + (y * 7) % 24)),$((y + 2))"); done
args+=(-fill "$red" -pointsize 15 -annotate +940+113 'EMERGENCY' -pointsize 18 -annotate +944+132 'STOP' -annotate +944+152 'INSIDE')
# Louvres, 0 210 256 256 (rows of slots, dark under a light lip).
for ((y = 218; y < 460; y += 20)); do
	for x in 8 92 176; do
		args+=(-fill '#0c0d0b' -draw "roundrectangle $x,$y $((x + 70)),$((y + 9)) 4,4"
			-fill '#ffffff40' -draw "rectangle $((x + 3)),$((y + 10)) $((x + 67)),$((y + 11))")
	done
done
# A roller shutter, 260 210 256 256.
args+=(-fill '#00000000')
for ((y = 212; y < 466; y += 12)); do
	args+=(-fill '#00000080' -draw "rectangle 260,$y 515,$((y + 2))" -fill '#ffffff28' -draw "rectangle 260,$((y + 3)) 515,$((y + 5))")
done
# The tractor's grille, 520 210 256 256: three columns of six-sided slots.
for r in 0 1 2 3 4 5 6 7 8; do
	y=$((224 + r * 26))
	for x in 532 614 696; do
		args+=(-fill '#0a0a09' -draw "polygon $x,$((y + 5)) $((x + 8)),$y $((x + 60)),$y $((x + 68)),$((y + 5)) $((x + 68)),$((y + 9)) $((x + 60)),$((y + 14)) $((x + 8)),$((y + 14)) $x,$((y + 9))")
	done
done
# Chequer plate, 780 210 240 240.
for ((y = 214; y < 446; y += 16)); do
	for ((x = 784; x < 1014; x += 16)); do
		if (((x + y) / 16 % 2)); then l="line $x,$y $((x + 9)),$((y + 9))"; else l="line $((x + 9)),$y $x,$((y + 9))"; fi
		args+=(-fill none -stroke '#00000055' -strokewidth 4 -draw "$l" -stroke '#ffffff88' -strokewidth 2 -draw "$l" -stroke none)
	done
done
# The tool cabinet's drawers, 0 480 256 300.
args+=(-fill '#00000090')
for y in 482 520 558 596 634 682 730 776; do args+=(-draw "rectangle 4,$y 251,$((y + 3))"); done
args+=(-fill '#b9bbb8')
for y in 490 528 566 604 644 692 740; do args+=(-draw "rectangle 14,$y 241,$((y + 7))"); done
# The nitrogen panel, 260 480 300 230, and its word, 570 480 300 60.
args+=(-fill '#d9d8d0' -draw 'rectangle 260,480 559,709')
for x in 290 330 370 410 450 490 530; do
	args+=(-fill "$black" -draw "$(gauge $x 512 17)" -fill "$white" -draw "$(gauge $x 512 13)" -stroke "$black" -strokewidth 2
		-draw "line $x,512 $((x - 7)),$((503 + x % 9))" -stroke none -fill '#a98a3c' -draw "$(gauge $x 552 10)")
done
args+=(-fill "$black" -draw "$(gauge 310 610 20)" -draw "$(gauge 380 610 20)" -fill "$white" -draw 'rectangle 420,580 550,700'
	-fill '#555550')
for ((y = 588; y < 696; y += 9)); do args+=(-draw "rectangle 428,$y $((500 + (y * 11) % 42)),$((y + 2))"); done
args+=(-fill "$white" -pointsize 58 -annotate +576+480 'NITROGEN')
# The hose cabinet's sign, 570 550 150 150, and an extinguisher's label, 730 550 100 130.
args+=(-fill "$white" -draw 'roundrectangle 572,552 718,698 8,8' -fill "$red" -draw 'roundrectangle 578,558 712,692 6,6'
	-fill "$white" -draw "$(gauge 636 632 40)" -fill "$red" -draw "$(gauge 636 632 28)" -fill "$white" -draw "$(gauge 636 632 16)"
	-draw 'polygon 640,592 704,592 704,604 640,604' -draw 'rectangle 696,584 706,612')
args+=(-fill "$white" -draw 'rectangle 730,550 829,679' -fill "$red" -draw 'rectangle 736,556 823,580' -fill '#44443f')
for ((y = 590; y < 672; y += 9)); do args+=(-draw "rectangle 738,$y $((790 + (y * 13) % 30)),$((y + 3))"); done
# A red and white reflective strip, 0 790 256 32; tyre pressure, 260 720 200 40.
for ((x = 0; x < 256; x += 32)); do
	args+=(-fill "$red" -draw "polygon $x,790 $((x + 16)),790 $((x + 32)),821 $((x + 16)),821"
		-fill "$white" -draw "polygon $((x + 16)),790 $((x + 32)),790 $((x + 48)),821 $((x + 32)),821")
done
# A wheel's face, 0 830 180 180: the disc's holes, its bolts and hub.
for a in 0 60 120 180 240 300; do
	read -r x y <<<"$(awk -v a=$a 'BEGIN { r = a * 3.14159 / 180; printf "%d %d", 90 + 66 * cos(r), 920 + 66 * sin(r) }')"
	args+=(-fill '#0c0c0b' -draw "$(gauge "$x" "$y" 11)")
done
for a in 0 36 72 108 144 180 216 252 288 324; do
	read -r x y <<<"$(awk -v a=$a 'BEGIN { r = a * 3.14159 / 180; printf "%d %d", 90 + 40 * cos(r), 920 + 40 * sin(r) }')"
	args+=(-fill '#00000090' -draw "$(gauge "$x" "$((y + 1))" 6)" -fill '#a9a9a2' -draw "$(gauge "$x" "$y" 4)")
done
args+=(-fill '#00000070' -draw "$(gauge 90 920 27)" -fill '#7d7d76' -draw "$(gauge 90 920 23)")
# The bench's top, planks, 200 830 300 90.
args+=(-fill '#8f6f47' -draw 'rectangle 200,830 499,919' -fill '#4c3820')
for y in 852 875 898; do args+=(-draw "rectangle 200,$y 499,$((y + 1))"); done
args+=(-fill "$black" -pointsize 30 -annotate +262+720 'T.P. 65 PSI')
magick "${args[@]}" -strip "$out"
