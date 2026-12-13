#!/usr/bin/env bash
# Runs Godot with a real renderer (screenshots, benches): on macOS as a hidden app that never takes
# the focus (open -g -j: it renders, no window shows); on Linux inside a private headless GNOME compositor (mutter
# --headless with a virtual monitor, its own D-Bus session) through its Xwayland: Godot's X11 driver, Vulkan on the GPU,
# no screen of the user's, so nothing shows and no desktop close request reaches it. WAYLAND_DISPLAY names no socket, so
# Godot cannot fall back to the desktop's Wayland (docs/rendering.md §1.5). Without mutter, or when Godot does not start
# there, it fails (exit 1). The virtual monitor is twice --resolution, so mutter neither shrinks nor maximizes the
# window.
# VAR=value words before `--` are passed to Godot's environment; the rest are Godot's arguments. --log-file is required:
# Godot's output goes there (open has no stdout), and the script prints it when Godot exits.
# The hidden window renders at the size it is given (--resolution); --fullscreen does not resize it. On a Mac with a
# Retina screen attached, Godot counts every screen in the Retina scale's pixels: a 2,560 x 1,440 monitor beside it
# reads 5,120 x 2,880 (DisplayServer.screen_get_size; the user's Dell U2719DC, 2026-11-13). A 5,120 x 2,880 picture
# made there is what that monitor shows fullscreen, halved by macOS (docs/real-hud.md "A 1× monitor beside a Retina
# screen"), not a 5K screen.
# Sound in the hidden Mac app (seen 2026-11-18): a player's position stayed frozen, so the radio's phrase queue held
# every call and what waits on it (a subtitle, a lesson's pass panel) never came. A test that waits on speech passes
# --audio-driver Dummy, which plays in real time.
#   tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 GUIDE_SHOTS=hud_nav -- --log-file /tmp/g.log --path iaf-reborn -- --guide-shots
set -euo pipefail
envs=()
while (($#)) && [[ $1 != -- ]]; do envs+=("$1"); shift; done
[[ ${1:-} == -- ]] && shift
args=()
log=""
while (($#)); do
	case $1 in
		--path | --log-file)
			v=$(cd "$(dirname "$2")" && pwd)/$(basename "$2")  # open starts Godot elsewhere: absolute paths
			[[ $1 == --log-file ]] && log=$v
			args+=("$1" "$v"); shift 2 ;;
		*) args+=("$1"); shift ;;
	esac
done
[[ -n $log ]] || { echo "godot_window.sh: --log-file is required" >&2; exit 2; }
if [[ $(uname) == Darwin ]]; then
	app=$(python3 -I -c 'import os, sys; p = os.path.realpath(sys.argv[1]); print(p[:p.find(".app") + 4])' "$(command -v godot)")
	envargs=()
	for e in ${envs[@]+"${envs[@]}"}; do envargs+=(--env "$e"); done
	open -W -g -j -n -a "$app" ${envargs[@]+"${envargs[@]}"} --args "${args[@]}"
else
	# Godot (and its mutter, Xwayland and dbus-daemon) must not outlive this script: a caller's `flock` lock fd is closed
	# for them, so a Godot hung at quit can't hold ~/.cache/iaf-gpu-bench.lock after a `timeout` killed this script
	# (2026-10-29: an orphaned Godot, then its X server, stalled every session's renders), and they run in their own
	# process group, which is killed when this script ends or is told to stop.
	for fd in "/proc/$$/fd/"*; do
		fd=${fd##*/}
		# The redirection on the eval, not on the loop: bash keeps the loop's saved stderr on an fd this loop would close.
		if ((fd > 2 && fd != 255)); then eval "exec $fd>&-" 2>/dev/null || true; fi
	done
	for c in mutter dbus-run-session; do
		command -v $c >/dev/null || { echo "godot_window.sh: $c is required for a hidden render" >&2; exit 1; }
	done
	res=1920x1080
	# GODOT_WINDOW_SCREENS=N in this script's environment gives N virtual monitors (the second-screen tests,
	# modern-iaf/docs/cockpit.md §9), the size of --resolution.
	more=()
	for ((i = 0; i < ${#args[@]} - 1; i++)); do [[ ${args[i]} == --resolution ]] && res=${args[i + 1]}; done
	for ((i = 1; i < ${GODOT_WINDOW_SCREENS:-1}; i++)); do more+=(--virtual-monitor "$res"); done
	out=$(mktemp)
	rm -f "$log"
	env -u DISPLAY -u XAUTHORITY -u WAYLAND_DISPLAY NO_AT_BRIDGE=1 GTK_A11Y=none ${envs[@]+"${envs[@]}"} \
		setsid dbus-run-session -- mutter --headless --wayland --wayland-display "iaf-hidden-$$" \
		--virtual-monitor $((2 * ${res%x*}))x$((2 * ${res#*x})) ${more[@]+"${more[@]}"} \
		-- env WAYLAND_DISPLAY=/nonexistent/iaf-no-desktop godot --display-driver x11 "${args[@]}" >"$out" 2>&1 &
	pid=$!
	# Stopping Godot ends mutter cleanly (its sockets gone); a mutter told to stop with Godot hung on (2026-12-04).
	trap 'pkill -TERM -s $pid -x godot || true; for _ in 1 2 3; do kill -0 $pid 2>/dev/null && sleep 1; done
		kill -KILL -- -$pid 2>/dev/null || true; rm -f "$out"' EXIT
	trap 'exit 143' TERM INT
	wait $pid || true
	# Started there, on the GPU: not on the desktop, not on llvmpipe (software Vulkan).
	if ! grep "Using Device" "$log" 2>/dev/null | grep -qv llvmpipe || grep -q "Display driver x11 failed" "$log"; then
		cat "$log" "$out" 2>/dev/null || true
		echo "godot_window.sh: Godot did not start in the hidden compositor (log $log)" >&2
		exit 1
	fi
fi
cat "$log"
