#!/usr/bin/env bash
# One game's Windows installer (docs/release.md §1) from its Windows bundle, with Inno Setup (tools/release/installer.iss):
#   tools/release/installer.sh <the bundle's .zip> <out dir>
# Writes <out dir>/<project>-nightly-windows-x86_64-setup.exe and prints its path. The version as bundle.sh's
# ($IAF_VERSION, else versions.txt's line + -nightly.$IAF_NIGHTLY). Needs 7z and Inno Setup's ISCC ($ISCC, default ISCC).
set -euo pipefail
cd "$(dirname "$0")/../.."
zip=$(cd "$(dirname "${1:?usage: tools/release/installer.sh <bundle .zip> <out dir>}")" && pwd)/$(basename "$1")
out=$(mkdir -p "${2:?out dir}" && cd "$2" && pwd)
project=$(basename "$zip")
project=${project%%-nightly-*}
base=$(awk -v p="$project" '$1 == p {print $2}' tools/release/versions.txt)
[[ -n $base ]] || { echo "installer: unknown game in $zip" >&2; exit 2; }
version=${IAF_VERSION:-$base-nightly.${IAF_NIGHTLY:-$(date -u +%Y%m%d)+$(git rev-parse --short HEAD)}}
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
(cd "$stage" && 7z x -bso0 "$(cygpath -w "$zip")")
src=$(ls -d "$stage"/*/)
src=${src%/}
name=$(basename "$src")
# MSYS2_ARG_CONV_EXCL: Git Bash would rewrite the /switches as paths of its own.
MSYS2_ARG_CONV_EXCL="*" "${ISCC:-ISCC}" /Q "/DProject=$project" "/DName=$name" "/DVersion=$version" "/DBase=$base" \
	"/DSource=$(cygpath -w "$src")" "/DOut=$(cygpath -w "$out")" "$(cygpath -w tools/release/installer.iss)"
echo "$out/$project-nightly-windows-x86_64-setup.exe"
