#!/usr/bin/env bash
# Copyright (c) 2026 Koloq contributors
# SPDX-License-Identifier: MIT OR Apache-2.0
#########################################################################################
# The code of the guide (doc/guide/*.md) is the code that runs: every block is checked.
#
#   ```koloq    a block of Koloq is built as it is written, a package of its own, in a
#               workspace made for the check: a `program` (src/main.kq) or a `module`
#               (src/lib.kq). Its manifest is the ```toml block just before it when that
#               block starts with [package] (its line `kam = ...` pointed at this
#               repository's kam); else one that depends on kam and on the examples
#               kitchen and bakery.
#   excerpt     a block after the line `<!-- guide: excerpt PATH -->` is a part of the file
#               PATH of the repository, copied: its lines are there, in this order. A line
#               `// ...` (or `# ...`) in the block skips lines of the file.
#   output      a ```text block after the line `<!-- guide: output -->` is what the last
#               program built prints, run by `koloq run` in the workspace of the check;
#               after `<!-- guide: output lines -->`, each of its lines is a line of what
#               the program prints (for an output that changes from run to run).
#
# A manifest shown to the user depends on kam by git and tag, never by a path
# (tests/manifests/check_shown.sh); the manifests the blocks build with are given the
# path of this repository's kam here, since the guide checks the current code.
#
# The guide names no rule, decision nor task of the specification: a line that does is
# refused too.
#
# Usage: tests/guide/check_guide.sh   with the Koloq toolchain on PATH; exit 0 when every
#        block passes, 1 otherwise. KAM_GUIDE_KEEP=1 keeps the workspace of the check.
#########################################################################################
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
GUIDE="$REPO/doc/guide"
# The repository as Koloq's tools read a path written in a manifest: under Git Bash (Windows),
# /c/... is no path to them, C:/... is.
REPO_TOOLS="$REPO"
if command -v cygpath >/dev/null 2>&1; then
    REPO_TOOLS="$(cygpath -m "$REPO")"
fi
WORK="$(mktemp -d "${TMPDIR:-/tmp}/kam-guide.XXXXXX")"
if [ "${KAM_GUIDE_KEEP:-}" = 1 ]; then
    echo "guide: the workspace of the check is kept in $WORK"
else
    trap 'rm -rf "$WORK"' EXIT
fi
BLOCKS="$WORK/blocks"
WS="$WORK/ws"
mkdir -p "$BLOCKS" "$WS"
failed=0

fail() {
    echo "guide: FAILED: $*"
    failed=1
}

. "$REPO/tests/manifests/user_form.sh"
shopt -s nullglob
pages=("$GUIDE"/*.md)
if [ ${#pages[@]} = 0 ]; then
    echo "guide: FAILED: no page in doc/guide"
    exit 1
fi

# ---- The references the guide must not make ------------------------------------------
# A rule (`r. 7`, `rule 12`), a decision (`NC-D510`, `D52`), a task (`T6`).
if grep -nE '(^|[^[:alnum:]_.-])(NC-D[0-9]+|D[0-9]+|T[0-9]+|r\. ?[0-9]+|[Rr]ules? [0-9]+)([^[:alnum:]]|$)' "${pages[@]}" \
        | sed "s#^$REPO/##" > "$WORK/refs.txt"; then
    while IFS= read -r line; do
        fail "$line: the guide names a rule, a decision or a task of the specification"
    done < "$WORK/refs.txt"
fi

# ---- The manifests shown ----------------------------------------------------------------
bash "$REPO/tests/manifests/check_shown.sh" "$REPO" || failed=1

# ---- The blocks -------------------------------------------------------------------------
# Each block goes to $BLOCKS/NNN.code; $BLOCKS/index lists, one line each:
#   NNN <TAB> page <TAB> line of its first code line <TAB> language <TAB> directive
for page in "${pages[@]}"; do
    base=$(find "$BLOCKS" -name '*.code' | wc -l)
    awk -v page="${page#$REPO/}" -v out="$BLOCKS" -v n="$base" '
        BEGIN { inside = 0; directive = "" }
        {
            if (!inside) {
                if ($0 ~ /^```/) {
                    lang = substr($0, 4); sub(/[ \t].*$/, "", lang)
                    inside = 1
                    n++
                    id = sprintf("%03d", n)
                    file = out "/" id ".code"
                    printf "" > file
                    printf "%s\t%s\t%d\t%s\t%s\n", id, page, FNR + 1, lang, directive >> (out "/index")
                    directive = ""
                    next
                }
                if ($0 ~ /^<!-- guide: .* -->[ \t]*$/) {
                    directive = $0
                    sub(/^<!-- guide: /, "", directive); sub(/ -->[ \t]*$/, "", directive)
                } else if ($0 !~ /^[ \t]*$/) {
                    directive = ""
                }
                next
            }
            if ($0 ~ /^```[ \t]*$/) { inside = 0; close(file); next }
            print >> file
        }
        END { if (inside) { printf "guide: FAILED: %s: a block is not closed\n", page; exit 1 } }
    ' "$page" || failed=1
done
[ -f "$BLOCKS/index" ] || { echo "guide: FAILED: the guide has no block"; exit 1; }

# Whether the lines of $1 (a block) are lines of the file $2, in order; `// ...` skips.
is_excerpt() {
    awk '
        NR == FNR { src[++n] = $0; next }
        {
            t = $0; sub(/^[ \t]+/, "", t); sub(/[ \t]+$/, "", t)
            if (t == "// ..." || t == "# ...") { seg++; next }
            blk[++m] = $0; segof[m] = seg
        }
        END {
            pos = 1; i = 1
            while (i <= m) {
                # the run of lines of one segment, found at or after pos
                j = i; while (j + 1 <= m && segof[j + 1] == segof[i]) j++
                found = 0
                for (s = pos; s + (j - i) <= n; s++) {
                    ok = 1
                    for (k = 0; k <= j - i; k++) if (src[s + k] != blk[i + k]) { ok = 0; break }
                    if (ok) { found = 1; pos = s + (j - i) + 1; break }
                }
                if (!found) { printf "%s", blk[i]; exit 1 }
                i = j + 1
            }
        }
    ' "$2" "$1"
}

# The file an excerpt is a part of. A manifest of an example is shown as a user writes it,
# its dependencies by git and tag (tests/manifests/user_form.sh), not by the paths the
# repository tests it with.
excerpt_source() {
    case "$1" in
        examples/*/koloq.toml)
            user_manifest "$REPO" "$REPO/$1" > "$WORK/excerpt.src"
            echo "$WORK/excerpt.src" ;;
        *) echo "$REPO/$1" ;;
    esac
}

# The manifest of a block without one of its own.
default_manifest() {
    cat <<EOF
[package]
name = "$1"
version = "0.1.0"
targets = ["$2"]

[dependencies]
kam = { path = "$REPO_TOOLS/kam" }
kitchen = { path = "$REPO_TOOLS/examples/kitchen" }
bakery = { path = "$REPO_TOOLS/examples/bakery" }

[resolution]
allow_global_libs = false
EOF
}

compiled=0; excerpts=0; outputs=0; others=0
members=()
pending_manifest=""     # the last block, when it is a manifest of a package
last_program=""         # the package of the last program built
# Two tables, one line per package, tab-separated (no associative array: bash 3.2 too):
#   $WORK/origins    package, "page:line" of its Koloq block
#   $WORK/expected   package, "all" (the whole output) or "lines" (some of its lines), the block
: > "$WORK/origins"
: > "$WORK/expected"
while IFS=$'\t' read -r id page line lang directive; do
    code="$BLOCKS/$id.code"
    if [[ "$directive" == excerpt\ * ]]; then
        src="${directive#excerpt }"
        if [ ! -f "$REPO/$src" ]; then
            fail "$page:$line: the excerpt names $src, which is not a file of the repository"
        elif ! missing="$(is_excerpt "$code" "$(excerpt_source "$src")")"; then
            fail "$page:$line: the excerpt is not in $src, from the line '$missing'"
        fi
        excerpts=$((excerpts + 1)); pending_manifest=""
        continue
    fi
    if [ "$directive" = output ] || [ "$directive" = "output lines" ]; then
        if [ -z "$last_program" ]; then
            fail "$page:$line: an output, and no program before it"
        else
            mode=all
            [ "$directive" = "output lines" ] && mode=lines
            printf '%s\t%s\t%s\n' "$last_program" "$mode" "$code" >> "$WORK/expected"
        fi
        outputs=$((outputs + 1)); pending_manifest=""
        continue
    fi
    if [ -n "$directive" ]; then
        fail "$page:$line: the directive '$directive' is not one of excerpt, output, output lines"
        continue
    fi
    if [ "$lang" = toml ] && [ "$(grep -v '^[[:space:]]*\(#.*\)\{0,1\}$' "$code" | head -1)" = "[package]" ]; then
        pending_manifest="$code"
        others=$((others + 1))
        continue
    fi
    if [ "$lang" != koloq ]; then
        others=$((others + 1)); pending_manifest=""
        continue
    fi
    # A block of Koloq: a package of its own.
    first="$(grep -v '^[[:space:]]*\(//.*\)\{0,1\}$' "$code" | head -1)"
    case "$first" in
        program\ *) kind=kqx; file=main.kq ;;
        module\ *)  kind=kqs; file=lib.kq ;;
        *) fail "$page:$line: a block of Koloq starts with 'program' or 'module' (or is an excerpt)"
           pending_manifest=""; continue ;;
    esac
    if [ -n "$pending_manifest" ]; then
        pkg="$(sed -n 's/^name *= *"\(.*\)"/\1/p' "$pending_manifest" | head -1)"
    else
        pkg="guide_$id"
    fi
    if [ -d "$WS/$pkg" ]; then
        fail "$page:$line: the package '$pkg' is the name of an earlier block too"
        pending_manifest=""; continue
    fi
    mkdir -p "$WS/$pkg/src"
    cp "$code" "$WS/$pkg/src/$file"
    if [ -n "$pending_manifest" ]; then
        sed "s#^kam *= *{.*#kam = { path = \"$REPO_TOOLS/kam\" }#" "$pending_manifest" > "$WS/$pkg/koloq.toml"
    else
        default_manifest "$pkg" "$kind" > "$WS/$pkg/koloq.toml"
    fi
    printf '%s\t%s\n' "$pkg" "$page:$line" >> "$WORK/origins"
    members+=("\"$pkg\"")
    [ "$kind" = kqx ] && last_program="$pkg"
    compiled=$((compiled + 1)); pending_manifest=""
done < "$BLOCKS/index"

# ---- The build of every block, at once ----------------------------------------------------
if [ ${#members[@]} -gt 0 ]; then
    (IFS=,; printf '[workspace]\nmembers = [%s]\n' "${members[*]}") > "$WS/koloq.toml"
    # The libraries kitchen and kam take by git, from the sources of this tree, as the
    # repository's own root does.
    printf '\n[patch]\nkam = { path = "%s/kam" }\nmetrics = { path = "%s/compat/metrics" }\n' "$REPO_TOOLS" "$REPO_TOOLS" >> "$WS/koloq.toml"
    if ! (cd "$WS" && koloq build) > "$WORK/build.out" 2>&1; then
        # The errors, at their page and line of the guide.
        awk -v ws="$WS/" '
            NR == FNR { split($2, o, ":"); page[$1] = o[1]; start[$1] = o[2]; next }
            /^ *(Compiling|Finished) / { next }
            {
                line = $0
                while ((i = index(line, ws)) > 0) {
                    rest = substr(line, i + length(ws))
                    pkg = rest; sub(/\/.*/, "", pkg)
                    if (!(pkg in page) || match(rest, /^[^\/]*\/src\/[a-z]*\.kq:[0-9]+/) == 0) break
                    n = substr(rest, RSTART, RLENGTH); sub(/.*:/, "", n)
                    line = substr(line, 1, i - 1) page[pkg] ":" (start[pkg] + n - 1) substr(rest, RLENGTH + 1)
                }
                print line
            }
        ' FS=$'\t' "$WORK/origins" "$WORK/build.out"
        fail "a block of the guide does not build"
    fi
fi

# ---- What the programs print -------------------------------------------------------------
if [ $failed = 0 ]; then
    while IFS=$'\t' read -r pkg mode block <&3; do
        where="$(awk -F'\t' -v p="$pkg" '$1 == p { print $2 }' "$WORK/origins")"
        got="$(cd "$WS" && koloq run -p "$pkg" 2>"$WORK/$pkg.err" </dev/null)"
        code=$?
        want="$(cat "$block")"
        same=1
        if [ "$mode" = lines ]; then
            while IFS= read -r one; do
                printf '%s\n' "$got" | grep -qxF -- "$one" || same=0
            done < "$block"
        elif [ "$got" != "$want" ]; then
            same=0
        fi
        if [ $code != 0 ] || [ $same = 0 ]; then
            fail "$where: the program exits $code and prints:"
            printf '%s\n' "$got" | sed 's/^/    /'
            echo "  and the guide says it prints ($mode):"
            printf '%s\n' "$want" | sed 's/^/    /'
            sed 's/^/  error output: /' "$WORK/$pkg.err" | grep -v 'has no effect' | head -20
        fi
    done 3< "$WORK/expected"
fi

echo "guide: ${#pages[@]} pages; $compiled blocks of Koloq built, $excerpts excerpts, $outputs outputs, $others other blocks"
if [ $failed != 0 ]; then
    echo "guide: FAILED"
    exit 1
fi
echo "guide: ok"
