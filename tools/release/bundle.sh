#!/usr/bin/env bash
# One game's release bundle for this OS (docs/release.md), from a checkout whose extension is built
# (target/release/libiaf_godot.*) and whose project is imported (godot --headless --path <project> --import):
#   tools/release/bundle.sh <modern-iaf|iaf-reborn> <out dir>
# Writes <out dir>/<project>-nightly-<linux-x86_64.tar.gz|windows-x86_64.zip|macos-arm64.dmg> and prints its path.
# The game's version: $IAF_VERSION, else tools/release/versions.txt's line + -nightly.$IAF_NIGHTLY (default
# <date>+<hash>: the nightly workflow passes one for all bundles, which manifest.sh lists).
# Needs Godot (GODOT, default godot) with its export templates; on macOS codesign and hdiutil, on Windows 7z.
# $IAF_TOOLS: a folder made by tools/release/tools_env.sh (GDAL and curl for setup), copied in as tools/.
# The export bakes the shaders into the .pck (Godot's shader baker, docs/release.md "Baked shaders"): it needs a
# rendering device, so it runs without --headless (on Linux under xvfb-run, with Mesa's software Vulkan where no GPU
# is). Where no device starts it exports again headless, unbaked, with a warning. $IAF_BAKE=0: headless, unbaked.
# Godot keeps the bake in <project>/.godot/exported, and the next export takes the shaders of unchanged resources from it.
# On macOS it imports the project again with ETC2 / ASTC textures (Apple silicon's) and leaves that import in its
# .godot folder: run `godot --headless --path <project> --import` after it in a checkout you play from.
set -euo pipefail
cd "$(dirname "$0")/../.."
project=${1:?usage: tools/release/bundle.sh <modern-iaf|iaf-reborn> <out dir>}
out=$(mkdir -p "${2:?out dir}" && cd "$2" && pwd)
godot=${GODOT:-godot}
case $project in
modern-iaf)
	name="Modern IAF"
	title="Modern IAF" title_he="הזרוע הארוכה (Modern IAF)" userdir="Modern IAF" setuplog=modern-iaf-setup
	install_he="התקנה" change_he="שינוי…" # its wizard's Hebrew buttons
	# What setup and the game read by path (Settings.disk_path, Settings.app_root): copied beside the game.
	files=(modern-iaf/data modern-iaf/branding modern-iaf/manuals/manuals.json modern-iaf/manuals/pdf shared/extra)
	;;
iaf-reborn)
	name="IAF Reborn"
	title="Jane's IAF reborn" title_he="Jane's IAF reborn" userdir=iaf-reborn setuplog=setup
	install_he=Install change_he="Change..." # its wizard is in English
	# The cockpit folder is what setup's `extras` step reads; guide_shots.gd is hashed for the guides' pictures.
	files=(iaf-reborn/setup/icon.png iaf-reborn/setup/guide_shots.gd iaf-reborn/branding shared/extra docs/guides
		modern-iaf/data/planes/_shared/cockpit)
	;;
*) echo "unknown project: $project" >&2; exit 2 ;;
esac
base=$(awk -v p="$project" '$1 == p {print $2}' tools/release/versions.txt)
version=${IAF_VERSION:-$base-nightly.${IAF_NIGHTLY:-$(date -u +%Y%m%d)+$(git rev-parse --short HEAD)}}
case $(uname -s) in
Linux) os=linux preset=Linux ext=tar.gz arch=x86_64 ;;
Darwin) os=macos preset=macOS ext=dmg arch=arm64 ;;
MINGW* | MSYS* | CYGWIN*) os=windows preset=Windows ext=zip arch=x86_64 ;;
*) echo "unknown OS: $(uname -s)" >&2; exit 2 ;;
esac
stage=$(mktemp -d)
keep=$(mktemp)
cp "$project/project.godot" "$keep"
trap 'cp "$keep" "$project/project.godot"; rm -rf "$stage" "$keep"' EXIT
# The version the front ends show (Settings.version), in the exported project only (put back on exit).
sed -i.bak "s|^config/version=.*|config/version=\"$version\"|" "$project/project.godot" && rm "$project/project.godot.bak"
echo "$project $version: exporting for $os"
# export_game <out file>: the export, baked when it can be; baked() tells from the .pck's file list.
# LC_ALL=C: a byte search; in a UTF-8 locale macOS' grep takes minutes on the binary.
baked() { LC_ALL=C grep -aqE 'shader_cache/[^ ]*\.(vulkan|metal|d3d12)\.cache' "$1" 2>/dev/null; }
# What the baker prints about a shader it left out (Godot 4.7.2's shader_baker_export_plugin.cpp and
# rendering_shader_container_metal.cpp).
bake_error="Metal compiler (returned|exited|created)|metal-dsymutil (tool|Compiler) |Unable to (create|write) temporary"
bake_error+="|Failed to compile code to native|Unable to retrieve SPIR-V|will be compiled at runtime on the device"
bake_error+="|limited to SPIR-V|Failed to determine Metal toolchain"
export_game() {
	if [[ ${IAF_BAKE:-1} == 1 ]]; then
		local run=("$godot") to
		[[ $os == linux ]] && run=(xvfb-run -a "$godot" --display-driver x11)
		# A hung windowed export falls through to the headless one after 45 minutes.
		to=$(command -v timeout || command -v gtimeout || true)
		[[ -n $to ]] && run=("$to" 2700 "${run[@]}")
		local log
		log=$(mktemp)
		# Scenes are exported anew with a kept bake: a saved scene leaves out what equals its scripts' defaults, and Godot
		# compares only the scene's own file.
		local kept=("$project"/.godot/exported/*/file_cache)
		if [[ -f ${kept[0]} ]]; then
			sed -i.bak '/\.tscn::/d' "${kept[@]}"
			rm "$project"/.godot/exported/*/file_cache.bak
		fi
		# Metal: the export's own editor compiles a shader only when it draws with it, not every variant of every material
		# it loads. The baker compiles all of them for the player either way.
		[[ $os == macos ]] && export GODOT_MTL_SHADER_LOAD_STRATEGY=lazy
		"${run[@]}" --audio-driver Dummy --path "$project" --export-release "$preset" "$1" 2>&1 | tee "$log" || true
		# Shaders the baker's target cannot hold, or that failed, are left to the first start (docs/release.md "Baked
		# shaders"). Such a bake is not kept: the next export tries them again.
		if grep -qE "$bake_error" "$log"; then
			echo "::warning::$project ($os): the shader baker left shaders unbaked; the first start compiles them"
			rm -rf "$project/.godot/exported"
		fi
		echo "$project: exported, looking for the baked shaders"
		local pck=${1%.*}.pck ok=0
		[[ $os == macos && -s $1 ]] && unzip -p "$1" '*.pck' >"$pck" || true
		[[ -s $1 ]] && baked "$pck" && ok=1
		[[ $os == macos ]] && rm -f "$pck"
		local packed
		packed=$(grep -c "Storing File: .*/shader_cache/" "$log" || true)
		rm -f "$log"
		if ((ok)); then
			echo "$project: shaders baked ($packed files)"
			return
		fi
		echo "::warning::$project ($os): no rendering device for the shader baker; this bundle compiles its shaders on the first start"
	fi
	# Godot lists the resources as done before it bakes: a stopped bake must not be taken for a whole one. Nor is this
	# unbaked export kept.
	rm -rf "$project/.godot/exported"
	"$godot" --headless --path "$project" --export-release "$preset" "$1"
	rm -rf "$project/.godot/exported"
}
if [[ $os == macos ]]; then
	# Apple silicon needs the ETC2 / ASTC textures: imported for this export only (the checkout imports S3TC / BPTC).
	awk '{print} /^\[rendering\]$/ {print "textures/vram_compression/import_etc2_astc=true"}' "$keep" >"$project/project.godot"
	sed -i.bak "s|^config/version=.*|config/version=\"$version\"|" "$project/project.godot" && rm "$project/project.godot.bak"
	"$godot" --headless --path "$project" --import
	export_game "$stage/app.zip"
	(cd "$stage" && unzip -q app.zip && rm app.zip)
	app=$(ls -d "$stage"/*.app)
	[[ $(basename "$app") == "$name.app" ]] || mv "$app" "$stage/$name.app"
	app="$stage/$name.app"
	root="$app/Contents/Resources"
else
	mkdir -p "$stage/$name"
	exe="$name.x86_64"
	[[ $os == windows ]] && exe="$name.exe"
	export_game "$stage/$name/$exe"
	root="$stage/$name"
fi
for f in "${files[@]}"; do
	mkdir -p "$root/$(dirname "$f")"
	cp -RL "$f" "$root/$f"
done
cp LICENSE docs/credits.md "$root/"
# The licences of the fonts built into the game library (the pilot guide PDFs, docs/credits.md).
mkdir -p "$root/licenses"
cp crates/iaf-tools/fonts/LICENSE-*.txt "$root/licenses/"
# Setup's outside programs (GDAL, curl), made by tools/release/tools_env.sh: the nightly passes them in $IAF_TOOLS.
if [[ -n ${IAF_TOOLS:-} ]]; then
	cp -R "$IAF_TOOLS" "$root/tools"
fi
file="$out/$project-nightly-$os-$arch.$ext"
rm -f "$file"
# README.txt beside the game's folder (or app), for players: install, the warning, setup, uninstall (tools/release/readme/, English
# then Hebrew): this OS's text with this game's setup part in it. On Windows CRLF and a UTF-8 BOM, for Notepad and
# Inno Setup; a checkout's own line ends are dropped first.
# Modern IAF's telemetry disclosure is its README.md section between the telemetry-<lang> marks (one text for both;
# modern-iaf/docs/telemetry-plan.md §4.6), without the heading's "## ".
telemetry() {
	[[ $project == modern-iaf ]] || return 0
	# Both marks must be there, or README.txt would ship without the disclosure (or with the rest of README.md).
	if ! grep -qx "<!-- telemetry-$1 -->" modern-iaf/README.md || ! grep -qx "<!-- /telemetry-$1 -->" modern-iaf/README.md; then
		echo "telemetry-$1 marks missing in modern-iaf/README.md" >&2
		return 1
	fi
	printf '\n'
	sed -n "/<!-- telemetry-$1 -->/,/<!-- \/telemetry-$1 -->/p" modern-iaf/README.md | sed -e '1d;$d' -e 's/^## //'
}
r=tools/release/readme eol= bom=
if [[ $os == windows ]]; then eol='\r' bom='\357\273\277'; fi # awk's -v expands the escapes
while IFS= read -r line; do
	case ${line%$'\r'} in
	@SETUP_EN@) cat "$r/$project.en.txt" && telemetry en ;;
	@SETUP_HE@) cat "$r/$project.he.txt" && telemetry he ;;
	*) printf '%s\n' "$line" ;;
	esac
done <"$r/$os.txt" | tr -d '\r' | sed -e "s|@TITLE@|$title|g" -e "s|@TITLE_HE@|$title_he|g" -e "s|@GAME@|$name|g" \
	-e "s|@FILE@|$(basename "$file")|g" -e "s|@PROJECT@|$project|g" -e "s|@USERDIR@|$userdir|g" -e "s|@SETUPLOG@|$setuplog|g" \
	-e "s|@INSTALL_HE@|$install_he|g" -e "s|@CHANGE_HE@|$change_he|g" |
	awk -v eol="$eol" -v bom="$bom" '{print (NR == 1 ? bom : "") $0 eol}' >"$stage/README.txt"
# A copy in the game's folder too: the Windows installer installs that folder, and an update replaces it.
[[ $os == macos ]] || cp "$stage/README.txt" "$root/README.txt"
case $os in
linux)
	printf '#!/bin/sh\n# The setup wizard again (to add an extra or redo a step).\nexec "$(dirname "$0")/%s" --setup "$@"\n' "$exe" >"$root/setup"
	chmod +x "$root/setup" "$root/$exe"
	tar -C "$stage" -czf "$file" "$name" README.txt
	;;
windows)
	printf '@rem The setup wizard again (to add an extra or redo a step).\r\n@start "" "%%~dp0%s" --setup\r\n' "$exe" >"$root/Setup.cmd"
	(cd "$stage" && 7z a -tzip -bso0 "$(cygpath -w "$file")" "$name" README.txt)
	;;
macos)
	# Unsigned (the user, 23 Nov 2026): an ad-hoc signature only, which Apple silicon needs to run the code at all.
	codesign --force --deep --sign - "$app"
	ln -s /Applications "$stage/Applications"
	# hdiutil fails now and then on CI's Macs ("Resource busy"): up to three tries.
	for try in 1 2 3; do
		hdiutil create -volname "$name" -srcfolder "$stage" -ov -format UDZO "$file" && break
		[[ $try == 3 ]] && exit 1
		sleep 10
	done
	;;
esac
echo "$file"
