#!/usr/bin/env bash
# Copyright (c) 2026 Koloq contributors
# SPDX-License-Identifier: MIT OR Apache-2.0
#########################################################################################
# The test of check_shown.sh: a manifest shown with a path is refused, with a clear message
# and a status other than 0; one shown by git and tag is accepted.
#########################################################################################
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
W="$(mktemp -d "${TMPDIR:-/tmp}/kam-shown-test.XXXXXX")"
trap 'rm -r "$W"' EXIT
mkdir -p "$W/doc/guide" "$W/examples/demo" "$W/site/pages" "$W/kam"
printf '[site]\nrepository = "https://github.com/koloq-lang/kam"\ntag = "v0.1.0"\n' > "$W/site/site.toml"
printf '[package]\nname = "kam"\nversion = "0.1.0"\n' > "$W/kam/koloq.toml"
rc=0

printf '# Demo\n\n```toml\n[dependencies]\nkam = { git = "https://github.com/koloq-lang/kam", tag = "v0.1.0", subdir = "kam" }\n```\n' > "$W/examples/demo/README.md"
if out="$(bash "$HERE/check_shown.sh" "$W" 2>&1)"; then
    echo "test_check_shown: a manifest by git and tag is accepted ... ok"
else
    echo "test_check_shown: FAILED: a manifest by git and tag is refused: $out"; rc=1
fi

printf '# Demo\n\n```toml\n[dependencies]\nkam = { path = "../../kam" }\n```\n' > "$W/examples/demo/README.md"
out="$(bash "$HERE/check_shown.sh" "$W" 2>&1)"; got=$?
if [ $got != 0 ] && printf '%s' "$out" | grep -q 'examples/demo/README.md:5: a manifest shown to the user depends on a package by a path'; then
    echo "test_check_shown: a manifest with a path is refused, with its line ... ok"
else
    echo "test_check_shown: FAILED: a manifest with a path: exit $got, said '$out'"; rc=1
fi

# The table form is refused too.
printf '# Demo\n\n```toml\n[dependencies.kam]\npath = "../../kam"\n```\n' > "$W/examples/demo/README.md"
out="$(bash "$HERE/check_shown.sh" "$W" 2>&1)"; got=$?
if [ $got != 0 ] && printf '%s' "$out" | grep -q 'examples/demo/README.md:5: a manifest shown to the user depends on a package by a path'; then
    echo "test_check_shown: a table [dependencies.kam] with a path is refused ... ok"
else
    echo "test_check_shown: FAILED: a table with a path: exit $got, said '$out'"; rc=1
fi

# Another repository or tag than those of site.toml is refused.
printf '# Demo\n\n```toml\n[dependencies]\nkam = { git = "https://example.org/x", tag = "v0.1.0", subdir = "kam" }\n```\n' > "$W/examples/demo/README.md"
out="$(bash "$HERE/check_shown.sh" "$W" 2>&1)"; got=$?
if [ $got != 0 ] && printf '%s' "$out" | grep -q 'README.md:5: a dependency shown is not by the repository and tag of site/site.toml'; then
    echo "test_check_shown: a git dependency other than site.toml's is refused ... ok"
else
    echo "test_check_shown: FAILED: another repository: exit $got, said '$out'"; rc=1
fi

# A path in a block that is not a manifest is not the business of the check.
printf '# Demo\n\n```text\nkam = { path = "x" }\n```\n' > "$W/examples/demo/README.md"
if bash "$HERE/check_shown.sh" "$W" >/dev/null 2>&1; then
    echo "test_check_shown: a block that is not a manifest is left alone ... ok"
else
    echo "test_check_shown: FAILED: a block of text is refused"; rc=1
fi

mkdir -p "$W/out/examples"
printf '<pre><code>kam = { path = &quot;../../kam&quot; }</code></pre>\n' > "$W/out/examples/demo.html"
out="$(bash "$HERE/check_shown.sh" --html "$W/out" 2>&1)"; got=$?
if [ $got != 0 ] && printf '%s' "$out" | grep -q 'demo.html:1: a manifest shown'; then
    echo "test_check_shown: a page of the site with a path is refused ... ok"
else
    echo "test_check_shown: FAILED: a page with a path: exit $got, said '$out'"; rc=1
fi
printf '<pre><code>[dependencies.kam]\npath = &quot;../../kam&quot;\n</code></pre>\n' > "$W/out/examples/demo.html"
out="$(bash "$HERE/check_shown.sh" --html "$W/out" 2>&1)"; got=$?
if [ $got != 0 ] && printf '%s' "$out" | grep -q 'demo.html:2: a manifest shown'; then
    echo "test_check_shown: a page of the site with a table and a path is refused ... ok"
else
    echo "test_check_shown: FAILED: a page with a table: exit $got, said '$out'"; rc=1
fi
exit $rc
