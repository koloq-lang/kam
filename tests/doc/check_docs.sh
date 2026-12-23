#!/usr/bin/env bash
# Copyright (c) 2026 Koloq contributors
# SPDX-License-Identifier: MIT OR Apache-2.0
#########################################################################################
# The comments of the reference. Every exported symbol of `kam` and `kam.testing` -- a
# function, a type, and each member of an exported type -- has its documentation comment
# (`/# ... #/`) just above it, with a summary. Besides:
#   - an exported function or type carries `@since`;
#   - a function (a method too) has one `@param` for each of its parameters, and an
#     `@returns` when it returns a value.
# `@throws` is written by the author, where the function raises: it is not checked.
#
#   tests/doc/check_docs.sh [file.kq ...]     the files of kam/src by default
#
# Exit status 0 when every symbol is documented, 1 otherwise, one line per fault.
#########################################################################################
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
if [ $# -gt 0 ]; then files=("$@"); else
    files=("$REPO"/kam/src/*.kq "$REPO"/kam/src/testing/*.kq)
fi
awk -v root="$REPO" '
function check(line, top,    sig, params, n, i, nm, rest) {
    if (doc == "") { fault(line, "no documentation comment"); return }
    if (top && doc !~ /@since/) fault(line, "no @since")
    if (line ~ /(^|[ ])fn[ ]/) {
        if (line ~ /fn[ ]+__/) return
        sig = line
        gsub(/fn\(\)/, "fn", sig)
        sub(/^[^(]*\(/, "", sig)
        rest = sig
        sub(/\).*$/, "", sig)
        n = split(sig, params, ",")
        for (i = 1; i <= n; i++) {
            nm = params[i]
            sub(/^[ \t]*/, "", nm); sub(/[ \t]*:.*$/, "", nm); sub(/^(var|val)[ \t]+/, "", nm)
            if (nm != "" && doc !~ ("@param[ \t]+" nm "([ \t]|$)")) fault(line, "no @param " nm)
        }
        if (rest ~ /\)[ \t]*->/ && doc !~ /@returns/) fault(line, "no @returns")
    }
}
function fault(line, why) { printf "%s:%d: %s: %s\n", substr(FILENAME, length(root) + 2), FNR, why, line; bad++ }
FNR == 1 { doc = ""; indoc = 0; intype = 0 }
{
    if (indoc) { doc = doc "\n" $0; if ($0 ~ /#\/[ \t]*$/) indoc = 0; next }
    if ($0 ~ /^[ \t]*\/#/) {
        doc = $0
        if ($0 !~ /#\/[ \t]*$/ || $0 ~ /^[ \t]*\/#[ \t]*$/ ) indoc = ($0 ~ /#\/[ \t]*$/ && $0 !~ /^[ \t]*\/#[ \t]*$/) ? 0 : 1
        next
    }
    if ($0 ~ /^[ \t]*$/ ) { next }
    if ($0 ~ /^[ \t]*\/\//) { next }
    if ($0 ~ /^export /) {
        check($0, 1)
        intype = ($0 ~ /(class|struct|enum|actor)[^(]*\{[ \t]*$/ && $0 !~ /export fn/)
        doc = ""; next
    }
    if (intype && $0 ~ /^}/) { intype = 0; doc = ""; next }
    if (intype && $0 ~ /^    [^ }\/]/ && $0 !~ /^    private[ \t]/) {
        check($0, 0)
    }
    doc = ""
}
END { exit bad > 0 }
' "${files[@]}" > "${TMPDIR:-/tmp}/kam-docs.$$"
rc=$?
cat "${TMPDIR:-/tmp}/kam-docs.$$"
n=$(wc -l < "${TMPDIR:-/tmp}/kam-docs.$$" | tr -d ' ')
rm -f "${TMPDIR:-/tmp}/kam-docs.$$"
if [ $rc != 0 ]; then echo "docs: FAILED: $n fault(s)"; exit 1; fi
echo "docs: every exported symbol is documented"
