#!/usr/bin/env bash
# Copyright (c) 2026 Koloq contributors
# SPDX-License-Identifier: MIT OR Apache-2.0
#########################################################################################
# The gate of the Koloq Actor Mesh: what a change must clear before it is pushed. It runs
# on the machine at hand, never on a paid CI.
#
#   tests/run_checks.sh                    every stage, in order
#   tests/run_checks.sh build test         those stages only (after `toolchain`)
#   tests/run_checks.sh --koloq b38        against another published build of Koloq
#   tests/run_checks.sh --list             the stages
#
# The stages:
#   toolchain  the Koloq toolchain the mesh is checked with. A development environment of
#              Koloq (KOLOQ_STD_BIN set, its tools first on PATH) is used as it is.
#              Otherwise the published build that tests/koloq-build names (or --koloq),
#              installed by the Koloq installer under ${KOLOQ_HOME:-~/.koloq}/toolchains/;
#              when it is missing, the stage prints the command that installs it, exit 2
#   build      koloq build: every package of the workspace
#   test       koloq test, for each package that has tests
#   guide      the code of the guide (doc/guide): every block of Koloq builds, every excerpt
#              is in its example, every output shown is what the program prints
#   smoke      the programs run (the examples session, bakery and hello-bus included), and print what they must
#   consumer   a package outside the repository, as a user writes it, takes kam and kitchen
#              by git (this repository, by file://, at the commit HEAD: what is not
#              committed is not seen), builds and prints kam's version: a path that leaves
#              the subdirectory of a published package fails here
#   bench      kam-bench local: the scenarios of the bench at the level N0 (S01, S02, S07),
#              each a session of programs and their agent on this machine; its report goes
#              to ${KAM_BENCH_REPORTS:-${KOLOQ_HOME:-~/.koloq}/kam/bench}, with the seed
#   doc        the reference (koloq doc) of kam and kam.testing builds without a warning, and
#              every exported symbol has its comment (tests/doc/check_docs.sh); it is left
#              in ${KOLOQ_TARGET_DIR:-target}/doc
#   site       site/build.sh: the site of KAM builds (in target/site), and none of its
#              links is broken, no manifest shown depends on a package by a path, and
#              the cases of its program hold (tests/site)
#   licenses   every file of the repository carries its license (its header, or REUSE.toml)
#   commits    every commit is by "Koloq contributors" and names no co-author nor tool
#
# It ends with one line per stage and a verdict; the exit status is 0 when every stage
# passed, 1 when one failed, 2 when the toolchain is missing.
#########################################################################################
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STAGES=(toolchain build test guide smoke consumer bench doc site licenses commits)
IDENTITY="Koloq contributors <noreply@koloq.org>"

KOLOQ_BUILD="$(tr -d ' \t\r\n' < "$REPO/tests/koloq-build")"
selected=()
while [ $# -gt 0 ]; do
    case "$1" in
        --list) printf '%s\n' "${STAGES[@]}"; exit 0 ;;
        --koloq) [ $# -ge 2 ] || { echo "run_checks: --koloq needs a build, such as b37" >&2; exit 2; }
                 KOLOQ_BUILD="$2"; shift ;;
        -h|--help) sed -n '5,41p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        -*) echo "run_checks: unknown option $1" >&2; exit 2 ;;
        *) found=0
           for s in "${STAGES[@]}"; do [ "$s" = "$1" ] && found=1; done
           [ $found = 1 ] || { echo "run_checks: no stage '$1' (--list)" >&2; exit 2; }
           selected+=("$1") ;;
    esac
    shift
done
[ ${#selected[@]} -gt 0 ] || selected=("${STAGES[@]}")

# The toolchain is always found first: every other stage runs it.
stage_toolchain() {
    if [ -n "${KOLOQ_STD_BIN:-}" ]; then
        echo "toolchain: the development environment of Koloq ($KOLOQ_STD_BIN)"
    else
        local home="${KOLOQ_HOME:-$HOME/.koloq}" bin=""
        # Under Git Bash (Windows) KOLOQ_HOME may be written C:/...: in PATH, its colon
        # would split it. Its POSIX form, /c/...
        if command -v cygpath >/dev/null 2>&1; then
            home="$(cygpath -u "$home")"
        fi
        for d in "$home"/toolchains/*+"$KOLOQ_BUILD"/bin; do
            [ -x "$d/koloq" ] && bin="$d"
        done
        if [ -z "$bin" ]; then
            echo "toolchain: Koloq $KOLOQ_BUILD is not installed in $home/toolchains. Install it with:"
            echo "  curl -fsSL https://koloq.org/install.sh | sh -s -- --version $KOLOQ_BUILD --no-use"
            return 2
        fi
        export PATH="$bin:$PATH"
    fi
    if ! command -v koloq >/dev/null 2>&1; then
        echo "toolchain: no koloq on PATH"
        return 2
    fi
    echo "toolchain: $(koloq --version)"
}

stage_build() {
    (cd "$REPO" && koloq build)
}

stage_test() {
    local rc=0 dir
    for dir in "$REPO"/*/tests "$REPO"/compat/*/tests "$REPO"/examples/*/tests; do
        [ -f "${dir%/tests}/koloq.toml" ] || continue
        local name
        name="$(sed -n 's/^name *= *"\(.*\)"/\1/p' "${dir%/tests}/koloq.toml" | head -1)"
        (cd "$REPO" && koloq test -p "$name") || rc=1
    done
    return $rc
}

# One run of a program of the workspace: its arguments, the exit status and the standard
# output it must give.
run_case() {
    local pkg="$1" code="$2" want="$3"; shift 3
    local out got
    out="$(cd "$REPO" && koloq run -p "$pkg" -- "$@" 2>/dev/null)"
    got=$?
    if [ "$got" != "$code" ] || [ "$out" != "$want" ]; then
        echo "smoke: FAILED: $pkg $*: exit $got, printed '$out' (wanted exit $code, '$want')"
        return 1
    fi
    echo "smoke: $pkg ${*:-(no argument)} ... ok"
}

# The program that serves in the smoke at hand, and its session directory. `smoke_end` stops
# that program and the agent of its session, and removes the directory: at the end of each
# smoke, and when the gate exits or is interrupted (a program started with & in a script
# ignores the SIGINT of Ctrl-C, and the agent it starts too).
SMOKE_SERVER=""
SMOKE_DIR=""
smoke_end() {
    if [ -n "$SMOKE_SERVER" ]; then
        kill "$SMOKE_SERVER" 2>/dev/null
        wait "$SMOKE_SERVER" 2>/dev/null
    fi
    if [ -n "$SMOKE_DIR" ]; then
        # The agent of this session: stopped here, not left to its delay.
        [ -f "$SMOKE_DIR/kam-agent.pid" ] && kill "$(head -1 "$SMOKE_DIR/kam-agent.pid")" 2>/dev/null
        rm -rf "$SMOKE_DIR"
    fi
    SMOKE_SERVER=""
    SMOKE_DIR=""
}
trap smoke_end EXIT
trap 'smoke_end; exit 130' INT
trap 'smoke_end; exit 143' TERM

# The example `session`, with the agent the build made: one program publishes a name, the
# first to open the bus starts kamagent, another program calls the name. Each is a node
# (kqvm --host --node), in a session directory of its own, removed at the end.
smoke_session() {
    local bin dir out got rc=0 i server
    bin="${KOLOQ_TARGET_DIR:-$REPO/target}/debug"
    if [ ! -f "$bin/session.kqx" ] || [ ! -f "$bin/kamagent.kqx" ]; then
        echo "smoke: FAILED: session: no session.kqx and kamagent.kqx in $bin (run the stage build first)"
        return 1
    fi
    dir="$(mktemp -d "${TMPDIR:-/tmp}/kam-smoke.XXXXXX")"
    SMOKE_DIR="$dir"
    chmod 700 "$dir"
    KAM_SESSION_DIR="$dir" KAM_AGENT="$bin/kamagent.kqx" KAM_AGENT_FILE="$dir/agent.toml" \
        kqvm --host --node greeter "$bin/session.kqx" serve >/dev/null 2>"$dir/serve.err" &
    server=$!
    SMOKE_SERVER=$server
    for i in $(seq 1 200); do
        ls "$dir"/kam-[0-9]*.sock >/dev/null 2>&1 && break
        sleep 0.05
    done
    out="$(KAM_SESSION_DIR="$dir" KAM_AGENT="$bin/kamagent.kqx" KAM_AGENT_FILE="$dir/agent.toml" \
        kqvm --host --node caller "$bin/session.kqx" Ada 2>"$dir/call.err")"
    got=$?
    if [ "$got" != 0 ] || [ "${out#hello Ada, from the session of }" = "$out" ]; then
        echo "smoke: FAILED: session: exit $got, printed '$out' (wanted 'hello Ada, from the session of <user>')"
        cat "$dir/serve.err" "$dir/call.err" 2>/dev/null
        rc=1
    else
        echo "smoke: session, two programs and kamagent ... ok"
    fi
    smoke_end
    return $rc
}

# The application `bakery`, of two packages (kitchen, bakery): one program publishes the oven
# of the kitchen, another calls it by the bus of the session. As in smoke_session, each is a node, in
# a session directory of its own, removed at the end.
smoke_bakery() {
    local bin dir out got rc=0 i server
    bin="${KOLOQ_TARGET_DIR:-$REPO/target}/debug"
    if [ ! -f "$bin/bakery.kqx" ] || [ ! -f "$bin/kamagent.kqx" ]; then
        echo "smoke: FAILED: bakery: no bakery.kqx and kamagent.kqx in $bin (run the stage build first)"
        return 1
    fi
    dir="$(mktemp -d "${TMPDIR:-/tmp}/kam-smoke.XXXXXX")"
    SMOKE_DIR="$dir"
    chmod 700 "$dir"
    KAM_SESSION_DIR="$dir" KAM_AGENT="$bin/kamagent.kqx" KAM_AGENT_FILE="$dir/agent.toml" \
        kqvm --host --node oven "$bin/bakery.kqx" serve >/dev/null 2>"$dir/serve.err" &
    server=$!
    SMOKE_SERVER=$server
    for i in $(seq 1 200); do
        ls "$dir"/kam-[0-9]*.sock >/dev/null 2>&1 && break
        sleep 0.05
    done
    out="$(KAM_SESSION_DIR="$dir" KAM_AGENT="$bin/kamagent.kqx" KAM_AGENT_FILE="$dir/agent.toml" \
        kqvm --host --node client "$bin/bakery.kqx" order bread 2>"$dir/order.err")"
    got=$?
    if [ "$got" != 0 ] || [ "${out#bread baked for }" = "$out" ]; then
        echo "smoke: FAILED: bakery: exit $got, printed '$out' (wanted 'bread baked for <user>')"
        cat "$dir/serve.err" "$dir/order.err" 2>/dev/null
        rc=1
    else
        echo "smoke: bakery, two packages and kamagent ... ok"
    fi
    smoke_end
    return $rc
}

# The example `hello-bus`: one program publishes `hello.echo`, another finds it and calls it.
# As in smoke_session, each is a node, in a session directory of its own, removed at the end.
smoke_hello_bus() {
    local bin dir out got rc=0 i server
    bin="${KOLOQ_TARGET_DIR:-$REPO/target}/debug"
    if [ ! -f "$bin/hello_bus.kqx" ] || [ ! -f "$bin/kamagent.kqx" ]; then
        echo "smoke: FAILED: hello-bus: no hello_bus.kqx and kamagent.kqx in $bin (run the stage build first)"
        return 1
    fi
    dir="$(mktemp -d "${TMPDIR:-/tmp}/kam-smoke.XXXXXX")"
    SMOKE_DIR="$dir"
    chmod 700 "$dir"
    KAM_SESSION_DIR="$dir" KAM_AGENT="$bin/kamagent.kqx" KAM_AGENT_FILE="$dir/agent.toml" \
        kqvm --host --node echo "$bin/hello_bus.kqx" publish >/dev/null 2>"$dir/publish.err" &
    server=$!
    SMOKE_SERVER=$server
    for i in $(seq 1 200); do
        ls "$dir"/kam-[0-9]*.sock >/dev/null 2>&1 && break
        sleep 0.05
    done
    out="$(KAM_SESSION_DIR="$dir" KAM_AGENT="$bin/kamagent.kqx" KAM_AGENT_FILE="$dir/agent.toml" \
        kqvm --host --node caller "$bin/hello_bus.kqx" call hello 2>"$dir/call.err")"
    got=$?
    if [ "$got" != 0 ] || [ "$out" != "echo: hello" ]; then
        echo "smoke: FAILED: hello-bus: exit $got, printed '$out' (wanted 'echo: hello')"
        cat "$dir/publish.err" "$dir/call.err" 2>/dev/null
        rc=1
    else
        echo "smoke: hello-bus, two programs and kamagent ... ok"
    fi
    smoke_end
    return $rc
}

stage_smoke() {
    local rc=0 version
    version="$(sed -n 's/^version *= *"\(.*\)"/\1/p' "$REPO/kam/koloq.toml" | head -1)"
    run_case kamagent 0 "kamagent $version" --version || rc=1
    run_case kamagent 2 "" || rc=1
    run_case kam-bench 0 "kam-bench $version" --version || rc=1
    run_case kam-bench 2 "" || rc=1
    run_case kam-bench 2 "" local --wait soon || rc=1
    run_case kam-bench 2 "" local S99 || rc=1
    run_case hello 0 "hello from kam $version" || rc=1
    smoke_session || rc=1
    smoke_bakery || rc=1
    smoke_hello_bus || rc=1
    return $rc
}

stage_consumer() {
    local work url rev version out rc=0
    if ! rev="$(git -C "$REPO" rev-parse -q --verify HEAD)"; then
        echo "consumer: no commit yet"
        return 1
    fi
    work="$(mktemp -d "${TMPDIR:-/tmp}/kam-consumer.XXXXXX")"
    url="file://$REPO"
    version="$(sed -n 's/^version *= *"\(.*\)"/\1/p' "$REPO/kam/koloq.toml" | head -1)"
    mkdir -p "$work/app/src"
    # kitchen depends on kam by git, on the public repository: [patch] takes kam from this
    # commit instead, by git as well. kam's own dependencies are left as it writes them (metrics
    # comes from the public repository): a patch of them would hide the fault this stage is for.
    cat > "$work/app/koloq.toml" <<EOT
[package]
name = "app"
version = "0.1.0"
targets = ["kqx"]

[dependencies]
kam = { git = "$url", rev = "$rev", subdir = "kam" }
kitchen = { git = "$url", rev = "$rev", subdir = "examples/kitchen" }

[patch]
kam = { git = "$url", rev = "$rev", subdir = "kam" }

[resolution]
allow_global_libs = false
EOT
    cat > "$work/app/src/main.kq" <<'EOT'
program app

import io
import kam
import kitchen

fn main() {
    io.println("kam " + kam.version())
}
EOT
    if ! (cd "$work/app" && koloq build >"$work/build.out" 2>&1); then
        echo "consumer: FAILED: a package that takes kam and kitchen by git does not build"
        cat "$work/build.out"
        rc=1
    elif ! out="$(cd "$work/app" && koloq run 2>"$work/run.err")" || [ "$out" != "kam $version" ]; then
        echo "consumer: FAILED: it prints '$out', not 'kam $version'"
        rc=1
    else
        echo "consumer: a package outside the repository takes kam and kitchen by git (${rev:0:7}) and prints kam $version"
    fi
    rm -rf "$work"
    return $rc
}

stage_site() {
    local out="${KOLOQ_TARGET_DIR:-$REPO/target}/site" rc=0
    bash "$REPO/tests/site/test_build_site.sh" || rc=1
    bash "$REPO/tests/manifests/test_check_shown.sh" || rc=1
    bash "$REPO/tests/manifests/check_shown.sh" "$REPO" || rc=1
    bash "$REPO/site/build.sh" "$out" || rc=1
    bash "$REPO/tests/manifests/check_shown.sh" --html "$out" || rc=1
    return $rc
}

# The bench at the level N0: every scenario of tier 0, under a seed drawn for the pass. A pass
# that fails prints the command that plays it again, under the same seed.
stage_bench() {
    local bin
    bin="${KOLOQ_TARGET_DIR:-$REPO/target}/debug"
    if [ ! -f "$bin/kam-bench.kqx" ] || [ ! -f "$bin/kamagent.kqx" ]; then
        echo "bench: FAILED: no kam-bench.kqx and kamagent.kqx in $bin (run the stage build first)"
        return 1
    fi
    kqvm "$bin/kam-bench.kqx" local
}

stage_doc() {
    local out rc=0
    bash "$REPO/tests/doc/check_docs.sh" || rc=1
    out="$(cd "$REPO" && koloq doc -p kam 2>&1)" || { echo "$out"; echo "doc: koloq doc failed"; return 1; }
    if printf '%s\n' "$out" | grep -qi 'warning'; then
        echo "$out"
        echo "doc: FAILED: koloq doc warns"
        rc=1
    else
        echo "doc: the reference is built, without a warning"
    fi
    return $rc
}

stage_guide() {
    bash "$REPO/tests/guide/check_guide.sh"
}

stage_licenses() {
    bash "$REPO/tests/license/check_licenses.sh"
}

stage_commits() {
    if ! git -C "$REPO" rev-parse --verify -q HEAD >/dev/null; then
        echo "commits: none yet"
        return 0
    fi
    if [ "$(git -C "$REPO" rev-parse --is-shallow-repository)" = "true" ]; then
        echo "commits: a shallow clone: fetch the whole history"
        return 1
    fi
    local bad=0 n=0 hash author committer subject
    while IFS=$'\t' read -r hash author committer subject; do
        n=$((n + 1))
        [ "$author" = "$IDENTITY" ] || { echo "commits: ${hash:0:7} $subject: the author is $author"; bad=$((bad + 1)); continue; }
        [ "$committer" = "$IDENTITY" ] || { echo "commits: ${hash:0:7} $subject: the committer is $committer"; bad=$((bad + 1)); continue; }
        if git -C "$REPO" log -1 --format=%B "$hash" \
            | grep -Eiq '^[[:space:]]*co-authored-by[[:space:]]*:|generated (with|by)|(^|[^[:alnum:]])(claude|anthropic|openai|chatgpt|gpt-?[0-9]|copilot|gemini|codex)([^[:alnum:]]|$)'; then
            echo "commits: ${hash:0:7} $subject: the message names a co-author or a tool"
            bad=$((bad + 1))
        fi
    done < <(git -C "$REPO" log --format='%H%x09%an <%ae>%x09%cn <%ce>%x09%s' HEAD)
    if [ $bad -gt 0 ]; then
        echo "commits: FAILED: $bad of $n commit(s) refused"
        return 1
    fi
    echo "commits: ok, $n"
}

stage_toolchain
rc=$?
if [ $rc != 0 ]; then
    echo "run_checks: toolchain missing"
    exit 2
fi
verdicts=("toolchain: ok")
failed=0
for s in "${selected[@]}"; do
    [ "$s" = toolchain ] && continue
    echo "== $s"
    if "stage_$s"; then
        verdicts+=("$s: ok")
    else
        verdicts+=("$s: FAILED")
        failed=1
    fi
done
echo "=="
printf '%s\n' "${verdicts[@]}"
if [ $failed = 0 ]; then echo "run_checks: PASSED"; else echo "run_checks: FAILED"; fi
exit $failed
