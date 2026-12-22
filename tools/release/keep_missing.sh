#!/usr/bin/env bash
# A nightly without every download (a bundle job failed or ran out of time, docs/release.md §4): each missing one is
# taken from the release <tag> as it is now, with its entry in the manifest, so its link and the update on start keep
# working (its version is the old one: no update is offered). Prints one line for each, for the release's notes.
#   tools/release/keep_missing.sh <dir with the new bundles and nightly.json> <tag>
# The workflow deletes the release after it, so it stops on any doubt: no new bundle in <dir>, GitHub not answering, a
# file that is not the one the old manifest lists.
set -euo pipefail
dir=${1:?usage: keep_missing.sh <dir> <tag>} tag=${2:?tag}
compgen -G "$dir/*-nightly-*" >/dev/null || { echo "no bundle was built: nothing to publish" >&2; exit 1; }
old=$(mktemp -d)
trap 'rm -rf "$old"' EXIT
# The old release's files; none only when GitHub says there is no such release.
if ! gh release view "$tag" --json assets -q '.assets[].name' >"$old/names" 2>"$old/err"; then
	grep -qi "release not found" "$old/err" || { cat "$old/err" >&2; exit 1; }
	: >"$old/names"
fi
if grep -qx nightly.json "$old/names"; then gh release download "$tag" -p nightly.json -D "$old"; fi
[[ -f $old/nightly.json ]] || echo '{"assets": []}' >"$old/nightly.json"
for p in modern-iaf iaf-reborn; do
	for f in linux-x86_64.tar.gz macos-arm64.dmg windows-x86_64.zip windows-x86_64-setup.exe; do
		name=$p-nightly-$f
		[[ -f $dir/$name ]] && continue
		entry=$(jq -c --arg n "$name" '.assets[] | select(.name == $n)' "$old/nightly.json")
		if [[ -z $entry ]] || ! grep -qx "$name" "$old/names"; then
			echo "- \`$name\`: no download"
			continue
		fi
		gh release download "$tag" -p "$name" -D "$old"
		echo "$(jq -r .sha256 <<<"$entry")  $old/$name" | sha256sum -c --quiet >&2
		jq --argjson e "$entry" '.assets += [$e]' "$dir/nightly.json" >"$old/new.json"
		mv "$old/$name" "$dir/$name"
		cp "$old/new.json" "$dir/nightly.json"
		echo "- \`$name\`: the build before, $(jq -r .version <<<"$entry")"
	done
done
