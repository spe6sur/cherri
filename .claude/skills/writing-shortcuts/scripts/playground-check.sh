#!/usr/bin/env bash
# Compile a .cherri file with this repo's compiler and with the older compiler the user's
# tool runs (the Cherri Shortcuts iOS app or playground.cherrilang.org), then diff the two
# plists action by action.
#
# Usage: bash .claude/skills/writing-shortcuts/scripts/playground-check.sh shortcuts/name.cherri
#
# TARGET_REF      tag or full 40-character commit hash of electrikmilk/cherri the user's tool
#                 runs (default v2.4.0)
# CHERRI_CACHE    where that compiler is fetched and built (default ~/.cache/cherri-playground)
#
# Exit status is non-zero when either compiler fails. A plist diff is printed for review, not treated as failure:
# some differences are known to be harmless format changes (see SKILL.md).
set -euo pipefail

if [ $# -ne 1 ] || [ ! -f "$1" ]; then
    sed -n '2,11p' "$0"
    exit 2
fi

source_file=$(realpath "$1")
source_dir=$(dirname "$source_file")
source_name=$(basename "$source_file")
repo=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
dump="$repo/.claude/skills/writing-shortcuts/scripts/dump-plist.py"
tag=${TARGET_REF:-${PLAYGROUND_TAG:-v2.4.0}}
cache=${CHERRI_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/cherri-playground}
release_bin="$cache/cherri-$tag"

if [ ! -x "$release_bin" ]; then
    echo "Building the $tag compiler..." >&2
    mkdir -p "$cache"
    rm -rf "$cache/src-$tag"
    # Fetching by ref works for tags and for commit hashes alike.
    git init --quiet "$cache/src-$tag"
    git -C "$cache/src-$tag" fetch --quiet --depth 1 https://github.com/electrikmilk/cherri.git "$tag"
    git -C "$cache/src-$tag" checkout --quiet FETCH_HEAD
    (cd "$cache/src-$tag" && go build -o "$release_bin" .)
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
(cd "$repo" && go build -o "$work/cherri-main" .)

status=0
compile() {
    local label=$1 binary=$2
    mkdir -p "$work/$label"
    cp -R "$source_dir/." "$work/$label/"
    # Outputs of earlier compiles copied along with the source would be mistaken for this compile's plist.
    find "$work/$label" -maxdepth 1 \( -name '*.plist' -o -name '*.shortcut' \) -delete
    echo "== $label compiler" >&2
    if ! (cd "$work/$label" && "$binary" "$source_name" --skip-sign -d --no-ansi >"$work/$label.log" 2>&1); then
        status=1
    fi
    # --debug prints the whole token list, so only surface problems.
    # A panic can start mid-line after a progress message such as "Generating Shortcut data...".
    grep -E -A8 '(Error|Warning|panic):|^Deprecat' "$work/$label.log" | grep -iv 'macos is required to sign' >&2 || true
    local plist
    plist=$(find "$work/$label" -maxdepth 1 -name '*.plist' ! -name '*_decompiled.plist' | head -1)
    if [ -z "$plist" ]; then
        echo "   no plist produced" >&2
        status=1
        return
    fi
    python3 -I "$dump" "$plist" --normalize >"$work/$label.txt"
    echo "   $(sed -n 2p "$work/$label.txt" | tr -d '#')" >&2
}

compile main "$work/cherri-main"
compile "target-$tag" "$release_bin"

if [ -f "$work/main.txt" ] && [ -f "$work/target-$tag.txt" ]; then
    if diff -u "$work/main.txt" "$work/target-$tag.txt" >"$work/diff.txt"; then
        echo "== plists are identical (UUIDs and client version aside)" >&2
    else
        echo "== plist differences (- main, + target $tag):" >&2
        cat "$work/diff.txt"
    fi
fi

exit $status
