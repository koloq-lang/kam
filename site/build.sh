#!/usr/bin/env bash
# Copyright (c) 2026 Koloq contributors
# SPDX-License-Identifier: MIT OR Apache-2.0
#########################################################################################
# Builds the site of KAM from the repository, then checks that none of its links is
# broken. The gate runs it (stage `site`); the Koloq toolchain of the gate is on PATH.
#
#   site/build.sh [OUT]   the site in OUT (default: target/site), replaced if it exists
#
# 1. koloq doc -p kam: the reference of the library, in a directory of its own;
# 2. site/build_site.kq, compiled into a temporary directory, renders the pages (site/pages,
#    doc/guide, examples/) in site/layout.html, copies site/assets and the reference
#    (under api/), and checks every link and anchor of the site.
# Exit 0, or 1 when a step fails or a link is broken. The site is static: open
# OUT/index.html, or serve OUT (python3 -m http.server -d OUT).
#########################################################################################
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${1:-${KOLOQ_TARGET_DIR:-$REPO/target}/site}"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/kamsite.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

if ! (cd "$REPO" && koloq doc -p kam --target-dir "$WORK/target" >"$WORK/doc.out" 2>&1); then
    echo "site: FAILED -- koloq doc -p kam"
    cat "$WORK/doc.out"
    exit 1
fi
if ! (cd "$WORK" && kqc "$REPO/site/build_site.kq" --kqx build_site.kqx -d "$WORK" -c "$WORK/cache" >"$WORK/kqc.out" 2>&1); then
    echo "site: FAILED -- site/build_site.kq did not compile"
    cat "$WORK/kqc.out"
    exit 1
fi
rm -rf "$OUT"
mkdir -p "$(dirname "$OUT")"
kqvm --heap-size 512M "$WORK/build_site.kqx" "$REPO" "$OUT" "$WORK/target/doc"
