#!/usr/bin/env bash
# Copyright (c) 2026 Koloq contributors
# SPDX-License-Identifier: MIT OR Apache-2.0
#########################################################################################
# The manifest of an example as a user must write it. In the repository an example depends
# on `kam` (and on the other examples) by a path, so that it is tested against the current
# code; where a user copies it, the dependency is by git and tag. The repository and the tag
# are those of site/site.toml, the one place that says them. Sourced by the checks of the
# guide and of the site.
#
#   site_value REPO KEY       the value of KEY in the [site] table of REPO/site/site.toml
#   user_manifest REPO FILE   FILE with each dependency `name = { path = "../../x" }` (or
#                             "../x") written as the git form
#########################################################################################
site_value() {
    sed -n "s/^$2 *= *\"\(.*\)\"/\1/p" "$1/site/site.toml" | head -1
}

user_manifest() {
    local repo="$1" file="$2" url tag
    url="$(site_value "$repo" repository)"
    tag="$(site_value "$repo" tag)"
    sed -E \
        -e "s#^([A-Za-z0-9_-]+) *= *\{ *path *= *\"\.\./\.\./([A-Za-z0-9_/-]+)\" *\}#\1 = { git = \"$url\", tag = \"$tag\", subdir = \"\2\" }#" \
        -e "s#^([A-Za-z0-9_-]+) *= *\{ *path *= *\"\.\./([A-Za-z0-9_/-]+)\" *\}#\1 = { git = \"$url\", tag = \"$tag\", subdir = \"examples/\2\" }#" \
        "$file"
}
