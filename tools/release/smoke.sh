#!/usr/bin/env bash
# Starts a release bundle headless (docs/release.md "Checks"): unpacks it, runs the game on an empty data folder for
# 900 frames (no data: the game opens its setup wizard; with arguments, until the game quits) and fails on a SCRIPT ERROR,
# the game's crash page or a missing version line.
#   tools/release/smoke.sh <bundle (.tar.gz, .zip, .dmg)> [more game arguments, e.g. -s <script>]
# The game's log: $SMOKE_LOG (default a temp file). $IAF_ASSETS_DIR, when set, is the data folder used.
set -euo pipefail
bundle=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
shift
work=$(mktemp -d)
mnt=
cleanup() {
	# mnt may be set with nothing mounted (the attach failed): the detach must not change the exit code.
	[[ -z $mnt ]] || hdiutil detach -quiet "$mnt" || true
	rm -rf "$work"
}
trap cleanup EXIT
case $bundle in
*.tar.gz) tar -C "$work" -xzf "$bundle" && exe=$(ls "$work"/*/*.x86_64) ;;
*.zip) (cd "$work" && 7z x -bso0 "$bundle") && exe=$(ls "$work"/*/*.exe) ;;
*.dmg)
	mnt="$work/mnt"
	# The image can still be busy after a slow bundling: up to three tries. No -quiet: it hides hdiutil's error.
	for try in 1 2 3; do
		hdiutil attach -nobrowse -readonly -mountpoint "$mnt" "$bundle" >/dev/null && break
		[[ $try == 3 ]] && { echo "smoke: cannot open the disk image" >&2; exit 1; }
		sleep 10
	done
	exe=$(ls "$mnt"/*.app/Contents/MacOS/*)
	;;
*) echo "unknown bundle: $bundle" >&2; exit 2 ;;
esac
# The files that setup and the 1998 game read by path from the bundle (docs/release.md "Checks"): a start without the
# player's CD reaches none of them.
if [[ ${bundle##*/} == iaf-reborn-* ]]; then
	root=$(dirname "$exe")
	[[ $exe == */MacOS/* ]] && root=$root/../Resources
	missing=0
	for f in modern-iaf/data/planes/_shared/cockpit/{tsd_map.json,rwrsymb.png,adi.png} \
		iaf-reborn/setup/{icon.png,guide_shots.gd} iaf-reborn/branding/icon.ico \
		shared/extra/planes/f15i/arm/arm.json docs/guides/{f16.md,f16.shots.json}; do
		[[ -f $root/$f ]] || { echo "smoke: the bundle lacks $f" >&2; missing=1; }
	done
	[[ $missing == 0 ]] || exit 1
fi
log=${SMOKE_LOG:-$work/game.log}
mkdir -p "$work/data"
export IAF_DEFAULT_SETTINGS=1 IAF_ASSETS_DIR=${IAF_ASSETS_DIR:-$work/data}
echo "smoke: $exe"
code=0
# With a script (-s …) the script decides when to quit.
quit=(--quit-after 900)
[[ $# -gt 0 ]] && quit=()
"$exe" --headless --audio-driver Dummy "${quit[@]}" --log-file "$log" "$@" || code=$?
grep -m1 "| version " "$log" || { echo "smoke: no version line in $log" >&2; exit 1; }
# A SCRIPT ERROR, or the game's own crash page (a "crash:" line: an engine error it caught).
if grep -qE "SCRIPT ERROR|^crash: " "$log"; then
	grep -E -A3 "SCRIPT ERROR|^crash: " "$log" | head -40 >&2
	exit 1
fi
[[ $code == 0 ]] || { echo "smoke: the game exited with $code" >&2; tail -20 "$log" >&2; exit 1; }
# Setup's bundled tools (tools_env.sh), in the environment Settings._use_bundled_tools sets (rebuilt here): GDAL
# with its OSM driver and PROJ's database, and https by curl and by GDAL's /vsicurl with the bundled CA file.
tools=$(dirname "$exe")/tools
[[ $exe == */MacOS/* ]] && tools=$(dirname "$exe")/../Resources/tools
if [[ -d $tools/bin ]]; then
	export GDAL_DATA=$tools/share/gdal PROJ_DATA=$tools/share/proj
	[[ -f $tools/ssl/cacert.pem ]] && export CURL_CA_BUNDLE=$tools/ssl/cacert.pem SSL_CERT_FILE=$tools/ssl/cacert.pem
	t=$tools/bin
	# Each output saved first: grep -q on a pipe can stop the writer (SIGPIPE) and fail the pipe under pipefail.
	out=$("$t/ogr2ogr" --formats)
	grep -Eq '^ *OSM -vector-' <<<"$out" || { echo "smoke: ogr2ogr has no OSM driver" >&2; exit 1; }
	out=$("$t/gdalsrsinfo" -o proj4 EPSG:2039)
	grep -q tmerc <<<"$out" || { echo "smoke: PROJ has no EPSG:2039" >&2; exit 1; }
	for p in gdalwarp gdal_translate gdalbuildvrt gdalinfo; do "$t/$p" --version >/dev/null; done
	# The https checks test the bundled curl, GDAL and CA file, not a data site's uptime: curl asks github.com (the
	# runner has just cloned from it); curl retries four times, GDAL its HTTP errors up to four times.
	"$t/curl" -fsSI --retry 4 --retry-all-errors --retry-delay 15 https://github.com/ >/dev/null ||
		{ echo "smoke: curl https failed" >&2; exit 1; }
	# MSYS2_ARG_CONV_EXCL: Git Bash on Windows would rewrite the /vsicurl/ path as a folder of its own.
	out=$(MSYS2_ARG_CONV_EXCL=/vsicurl GDAL_HTTP_MAX_RETRY=4 GDAL_HTTP_RETRY_DELAY=15 "$t/gdalinfo" /vsicurl/https://copernicus-dem-30m.s3.amazonaws.com/Copernicus_DSM_COG_10_N31_00_E034_00_DEM/Copernicus_DSM_COG_10_N31_00_E034_00_DEM.tif)
	grep -q "Size is 3600" <<<"$out" || { echo "smoke: GDAL's /vsicurl failed" >&2; exit 1; }
	echo "smoke: bundled GDAL and curl OK"
fi
echo "smoke: OK"
