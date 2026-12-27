#!/usr/bin/env bash
# CI only (docs/ci.md): runs the given Godot tests (default: every tests/godot/test_*.gd and modern-iaf/tests/test_*.gd)
# headless without game data, several at once, 60 s each, each in its own project (modern-iaf/tests/ in modern-iaf),
# prints each result as it comes (a failure or timeout with its FAIL lines and its output's last 40 lines), and writes
# a pass / fail / needs-data / timeout table to $GITHUB_STEP_SUMMARY (or stdout). Exit 1 on a fail or timeout.
# "needs-data" is a guess: a failing run whose errors name assets/ (the boot splash's missing image aside).
set -uo pipefail
cd "$(dirname "$0")/.."
tests=("$@")
[[ $# == 0 ]] && tests=(tests/godot/test_*.gd modern-iaf/tests/test_*.gd)
out=${GODOT_TESTS_OUT:-$(mktemp -d "${TMPDIR:-/tmp}/godot-tests.XXXXXX")}
command -v cygpath >/dev/null && out=$(cygpath -m "$out") # Godot on Windows wants D:/a/..., not /d/a/...
mkdir -p "$out"
export out
# macOS: coreutils' timeout is gtimeout (brew install coreutils); its bash is 3.2.
to=$(command -v timeout || command -v gtimeout)
export to
# A test's name in the results (Modern IAF's with sim_, as both projects have a test_setup_wizard) and its project.
name() { if [[ $1 == modern-iaf/* ]]; then echo "sim_$(basename "$1" .gd)"; else basename "$1" .gd; fi; }
export -f name

one() {
	local t=$1 n r s=$SECONDS proj=iaf-reborn
	n=$(name "$t")
	[[ $t == modern-iaf/* ]] && proj=modern-iaf
	local env=()
	[[ $n == *test_setup_wizard ]] && env=(IAF_ASSETS_DIR="$out/$n-assets") && mkdir -p "$out/$n-assets"
	# The tests flown at a fixed frame time (each one's header; tools/test.sh the same).
	local fixed=()
	case $n in sim_test_card_landing | sim_test_checklist_card | sim_test_radar_cold | sim_test_formation_lessons | sim_test_lessons_navigation) fixed=(--fixed-fps 60) ;; sim_test_big_fight) fixed=(--fixed-fps 30) ;; esac
	env ${env[@]+"${env[@]}"} IAF_DEFAULT_SETTINGS=1 "$to" -k 5 60 godot --log-file "$out/$n.log" --headless \
		--audio-driver Dummy ${fixed[@]+"${fixed[@]}"} --path "$proj" -s "../$t" >"$out/$n.out" 2>&1
	local rc=$? f="$out/$n.out"
	if [[ $rc == 124 || $rc == 137 ]]; then
		r=timeout
	elif grep -q "RESULT PASS" "$f" && ! grep -q "SCRIPT ERROR" "$f"; then
		r=pass
	elif grep -q "^NEEDS DATA" "$f" || grep -E "ERROR|FAIL" "$f" | grep -v "boot splash\|back0.png" | grep -q "assets/"; then
		r=needs-data
	else
		r=fail
	fi
	echo "$r" >"$out/$n.r"
	local line
	line="$r $n ($((SECONDS - s)) s) $(grep -E "^NEEDS DATA|^FAIL|SCRIPT ERROR|ERROR" "$f" | grep -v "boot splash\|back0.png" | head -1 | cut -c1-160)"
	# A failure's exit code: the one clue when Godot dies at start-up with no output (Windows, main 1b0a60bb0 attempt 1).
	[[ $r == fail ]] && line+=" (exit $rc)"
	# A failure or timeout: its FAIL lines and the output's tail, in one write so parallel tests seldom interleave.
	[[ $r == fail || $r == timeout ]] && line+=$'\n'"$(grep -E "^FAIL|SCRIPT ERROR" "$f" | head -20; echo "--- $n: last 40 lines"; tail -n 40 "$f")"
	echo "$line"
}
export -f one
printf '%s\n' "${tests[@]}" | xargs -P "${JOBS:-6}" -I{} bash -c 'one {}'

table="| test | result | first error |"$'\n'"|---|---|---|"$'\n'
for t in "${tests[@]}"; do
	n=$(name "$t")
	r=$(cat "$out/$n.r")
	why=""
	[[ $r != pass ]] && why=$(grep -E "^NEEDS DATA|^FAIL|SCRIPT ERROR|ERROR" "$out/$n.out" | grep -v "boot splash\|back0.png" |
		head -1 | cut -c1-140 | tr '|' '/')
	table+="| $n | $r | $why |"$'\n'
done
{
	echo "### Godot tests without game data (${RUNNER_OS:-local})"
	echo
	for r in pass fail needs-data timeout; do echo "- $r: $(cat "$out"/*.r | grep -cx "$r")"; done
	echo
	echo "<details><summary>per test</summary>"
	echo
	echo "$table"
	echo "</details>"
} >>"${GITHUB_STEP_SUMMARY:-/dev/stdout}"
# Success only when grep finds no fail or timeout (1); a match (0) or a missing result file (2) fails. No pipe: under
# pipefail, grep -q quitting early would break cat's pipe and turn the status around.
grep -qxE "fail|timeout" "$out"/*.r
[[ $? == 1 ]]
