#!/usr/bin/env bash
# Copyright (c) 2026 Koloq contributors
# SPDX-License-Identifier: MIT OR Apache-2.0
#########################################################################################
# The cases of site/build_site.kq that the site itself does not show: the words of the
# repository are filled in before the code is coloured, the shell colouring knows a command
# that goes on after a "\" and a comment after a tab, and the build fails when a page of the
# reference keeps the banner of Koloq. It builds the program of the site on a copy of the
# repository with one more page, and a reference of its own.
#########################################################################################
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
W="$(mktemp -d "${TMPDIR:-/tmp}/kam-site-test.XXXXXX")"
trap 'rm -r "$W"' EXIT
rc=0
ok() { echo "test_build_site: $1 ... ok"; }
bad() { echo "test_build_site: FAILED: $1"; rc=1; }

R="$W/repo"
mkdir -p "$R/kam" "$R/tests"
cp -R "$REPO/site" "$REPO/doc" "$REPO/examples" "$R/"
cp "$REPO/kam/koloq.toml" "$R/kam/"
cp "$REPO/tests/koloq-build" "$R/tests/"
printf '%s\n' '# Fixture' '' 'Fixture page.' '' '```koloq' 'var u = @@KOLOQ@@' '```' '' '```sh' 'koloq add kam \' '    --branch x' 'ls	# a comment after a tab' '```' > "$R/doc/guide/08-fixture.md"

if ! (cd "$W" && kqc "$R/site/build_site.kq" --kqx build_site.kqx -d "$W" -c "$W/cache" > "$W/kqc.out" 2>&1); then
    bad "site/build_site.kq did not compile"; cat "$W/kqc.out"; exit 1
fi

# A reference whose only page is the plain index of a workspace: no banner, nothing to change.
mkdir -p "$W/ref-plain"
printf '<!doctype html><title>Documentation</title><h1>Documentation</h1>\n' > "$W/ref-plain/index.html"
out="$(kqvm --heap-size 512M "$W/build_site.kqx" "$R" "$W/out1" "$W/ref-plain" 2>&1)"
page="$W/out1/guide/08-fixture.html"
if [ -f "$page" ]; then
    if grep -q 'KOLOQ' "$page"; then bad "a word of the repository is cut by the colouring: $(grep -m1 'KOLOQ' "$page")"
    elif grep -q 'koloq.org' "$page"; then ok "the words of the repository are filled in before the colouring"
    else bad "the fixture page does not show the address of Koloq"; fi
    if grep -q '<span class="nb">--branch</span>' "$page" && ! grep -q '<span class="nf">--branch' "$page"; then
        ok "the line after a \\ goes on the command"
    else bad "the line after a \\ starts a command: $(grep -m1 'branch' "$page")"; fi
    if grep -q '<span class="c1"># a comment after a tab</span>' "$page"; then ok "a # after a tab is a comment"
    else bad "a # after a tab is not a comment: $(grep -m1 'comment' "$page")"; fi
else
    bad "the fixture page was not built: $out"
fi
if printf '%s' "$out" | grep -q 'FAILED -- .*banner'; then bad "the plain index of the reference was refused: $out"
else ok "a page of the reference without banner is left alone"; fi

# A page with a banner that build_site.kq cannot find is a failure of the build.
mkdir -p "$W/ref-kept"
printf '<!doctype html><title>kam — Koloq Docs</title><header><a href="../index.html" class="kq-brand"><span class="kq-brand-name">Koloq</span></a></header>\n' > "$W/ref-kept/index.html"
out="$(kqvm --heap-size 512M "$W/build_site.kqx" "$R" "$W/out2" "$W/ref-kept" 2>&1)"; got=$?
if [ $got != 0 ] && printf '%s' "$out" | grep -q 'FAILED -- .*index.html: the banner of koloq doc is not where build_site.kq looks for it'; then
    ok "a page that keeps the banner of Koloq fails the build"
else bad "a page that keeps the banner of Koloq: exit $got, said '$out'"; fi
exit $rc
