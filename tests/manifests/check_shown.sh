#!/usr/bin/env bash
# Copyright (c) 2026 Koloq contributors
# SPDX-License-Identifier: MIT OR Apache-2.0
#########################################################################################
# A manifest shown to a user never depends on a package by a path: a path is what the
# repository uses to test its examples, and it leads nowhere on the machine of a user, who
# writes the dependency by git and tag. The repository and the tag shown are those of
# site/site.toml, the one place that says them, and its tag is the version of kam.
#
#   tests/manifests/check_shown.sh [ROOT]   ROOT is the repository (default: this one)
#   tests/manifests/check_shown.sh --html DIR   the pages of a site built in DIR
#
# The first form reads every ```toml block of doc/guide/*.md, examples/*/README.md and
# site/pages/*.md of ROOT; the second the pages of the site. Exit 0 when no block has a
# dependency by a path (`kam = { path = ... }` or a table `[dependencies.kam]` with a
# `path`) nor a git dependency other than the repository and tag of site.toml; 1 otherwise,
# with one line per fault.
#########################################################################################
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
. "$REPO/tests/manifests/user_form.sh"
failed=0
msg() {
    echo "manifests: FAILED: $1:$2: a manifest shown to the user depends on a package by a path; show the dependency by git and tag"
    failed=1
}
other() {
    echo "manifests: FAILED: $1:$2: a dependency shown is not by the repository and tag of site/site.toml ($URL, $TAG)"
    failed=1
}

# In a table of dependencies (`[dependencies]`, `[dev-dependencies]`, `[dependencies.kam]`)
# a `path` is a dependency by a path, wherever it is written.
TABLE='\[(dev-|build-)?dependencies(\.[A-Za-z0-9_-]+)?\]'
# Given to awk by the environment, never by -v: -v reads escape sequences, and gawk (Git
# Bash's awk) turns `\[` into `[`, a bracket expression that never closes.
export KAM_MANIFEST_TABLE="$TABLE"

if [ "${1:-}" = "--html" ]; then
    [ -d "${2:-}" ] || { echo "manifests: no site in '${2:-}'" >&2; exit 2; }
    while IFS=$'\t' read -r file line; do
        msg "$file" "$line"
    done < <(find "$2" -name '*.html' -not -path '*/api/*' | while read -r f; do
        awk -v file="$f" '
            BEGIN { table = ENVIRON["KAM_MANIFEST_TABLE"] }
            $0 ~ table { dep = 1; if ($0 ~ /path *=/) { printf "%s\t%d\n", file, FNR } ; next }
            /<\/pre>/ { dep = 0 }
            /(^|>)\[[^]]*\]/ { dep = 0 }
            /\{ *path *=/ { printf "%s\t%d\n", file, FNR; next }
            dep && /(^|[>[:space:]])path *= *&quot;/ { printf "%s\t%d\n", file, FNR }
        ' "$f"
    done)
    [ $failed = 0 ] && echo "manifests: no path dependency in the pages of the site"
    exit $failed
fi

ROOT="${1:-$REPO}"
URL="$(site_value "$ROOT" repository)"
TAG="$(site_value "$ROOT" tag)"
VERSION="$(sed -n 's/^version *= *"\(.*\)"/\1/p' "$ROOT/kam/koloq.toml" | head -1)"
if [ -f "$ROOT/kam/koloq.toml" ] && [ "$TAG" != "v$VERSION" ]; then
    echo "manifests: FAILED: site/site.toml: the tag '$TAG' is not the version of kam, v$VERSION"
    failed=1
fi
shopt -s nullglob
files=("$ROOT"/doc/guide/*.md "$ROOT"/examples/*/README.md "$ROOT"/site/pages/*.md)
WORK="$(mktemp -d "${TMPDIR:-/tmp}/kam-shown.XXXXXX")"
trap 'rm -r "$WORK"' EXIT
for f in "${files[@]}"; do
    # One line "kind<TAB>line" per fault: p a path, o another git dependency.
    awk -v url="$URL" -v tag="$TAG" '
        BEGIN { table = ENVIRON["KAM_MANIFEST_TABLE"] }
        /^```/ { if (inside) { inside = 0 } else { inside = ($0 ~ /^```toml/); dep = 0 } ; next }
        !inside { next }
        /^\[/ { dep = ($0 ~ table) ; if ($0 ~ /path *=/) { printf "p\t%d\n", FNR } ; next }
        /\{[^}]*path *=/ { printf "p\t%d\n", FNR; next }
        dep && /^[ \t]*path *=/ { printf "p\t%d\n", FNR; next }
        /git *= *"/ {
            # A page of the site may say them by the words the site fills in.
            if ((index($0, "git = \"" url "\"") == 0 && index($0, "git = \"@@REPOSITORY@@\"") == 0) ||
                (index($0, "tag = \"" tag "\"") == 0 && index($0, "tag = \"@@TAG@@\"") == 0)) { printf "o\t%d\n", FNR }
        }
    ' "$f" > "$WORK/faults"
    while IFS=$'\t' read -r kind line; do
        if [ "$kind" = p ]; then msg "${f#$ROOT/}" "$line"; else other "${f#$ROOT/}" "$line"; fi
    done < "$WORK/faults"
done
[ $failed = 0 ] && echo "manifests: no path dependency in a manifest shown (${#files[@]} pages)"
exit $failed
