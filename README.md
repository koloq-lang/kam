# Koloq Actor Mesh

The Koloq Actor Mesh (KAM) lets the actors of several processes and machines find,
call and supervise one another as the actors of one program do. It is written in
[Koloq](https://koloq.org), as a Koloq workspace; the native functions and the changes
of the virtual machine it needs live in the Koloq repository itself.

**Status: tier 0 under way.** `kam` has the bus of a process (`kam.open(kam.Scope.PROCESS)`),
which a program's tests run on, and the bus of a user's session (`kam.open()`), on which the
programs of one user of a machine publish and call actors without a cluster: the first of
them starts the agent, `kamagent`, which holds the directory of that bus. Its actors are
measured as they work (the `kam_*` series of the specification, 13.2), which
`kam.telemetry_text()` gives and `kam.mount_telemetry(server)` serves (`/metrics`, `/livez`,
`/readyz`); the runtime's own entries of the journal (13.1) go to standard error, or where
`KAM_JOURNAL` says (`off`, or a file). `kam.testing` is the bench at tier 0 (several programs
and their agent), and `kam-bench local` plays its scenarios S01, S02 and S07 on the machine
at hand (the level N0).

New to KAM? Start with [the guide](doc/guide/README.md): what tier 0 gives, your first actor on
the bus, the kinds of names, the failures, the agent, the tests.

## What is in this repository

| Directory | What |
|---|---|
| `kam` | the library: `import kam` (a `kqs` library), and the bench, `import kam.testing` |
| `kamagent` | the agent (a program); today in its mode "session", one per user's session |
| `kam-bench` | the benches: `local` (one machine) today; `multi` (several) and `soak` (a long run) to come |
| `examples` | programs that use the library, one directory each; `bakery` and `kitchen` are one application of two packages; `hello-bus` shows one thing, with its README and its tests |
| `doc/guide` | the guide of KAM, for a Koloq developer who meets it: from the first actor on the bus to its tests |
| `compat/metrics` | Koloq's module `metrics`, which b37 lacks: the same API, its store in an actor; removed once the build of `tests/koloq-build` has it |
| `site` | the site of KAM, built from this repository (`site/build.sh`) |
| `tests` | the gate (`run_checks.sh`), the license check, the check of the guide's code, the Koloq build the mesh is checked with (`koloq-build`) |

`kamctl` and `kamdeploy`, the commands that drive and deploy a mesh, will join them.

## The Koloq version

KAM 0.1.0 needs Koloq `1.0.0-rc.3`, not published yet: it brings the actor manifest of
the mesh (`[[bus.actor]]`, `factory`, `[application]`) and the checks of its tables. Until
it is, build Koloq from the `main` branch of its repository,
[koloq-lang/koloq](https://github.com/koloq-lang/koloq), as its
[`doc/BUILDING.md`](https://github.com/koloq-lang/koloq/blob/main/doc/BUILDING.md) says,
and put its tools on the `PATH`.

Once `1.0.0-rc.3` is published, the mesh is built and checked with that build, named in
`tests/koloq-build`, and the root `koloq.toml` states the same requirement
(`[toolchain] required`), so that a build with an older toolchain fails. Install it beside
any other, without making it the default:

```sh
curl -fsSL https://koloq.org/install.sh | sh -s -- --version <build> --no-use
```

## The bus of a session

Two programs of one user talk on the bus `local`, with nothing installed but Koloq
(`examples/session`):

```sh
koloq build
kqvm --host --node greeter target/debug/session.kqx serve &   # publishes `greeter`
kqvm --host --node caller  target/debug/session.kqx Ada       # hello Ada, from the session of <user>
```

- **A program on this bus is a node of the virtual machine**, started with
  `kqvm --host --node NAME`, the name being its own in the session: the messages go from one
  program to the other on a link of `net.link`, over a local socket, never through the agent.
  `koloq run` starts no node: a program started by it gets `BusUnavailableException`, which
  says so.
- **The first program that opens the bus starts the agent**, as the node `kamagent`: the
  program named by `KAM_AGENT` (a `.kqx`, or a command), else `kamagent.kqx` beside the
  program, else `kamagent` on the `PATH`. The agent stops when no program has used it for
  its delay, 60 s unless its file says otherwise.
- **The directory of the session** holds the sockets and the locks: `KAM_SESSION_DIR`, else
  `$XDG_RUNTIME_DIR/koloq`, else `run` under `$KOLOQ_HOME` (`~/.koloq`). It is the user's
  alone (`0700`): the agent and the programs refuse one open to other accounts, and refuse a
  peer the system names as another user.
- **The file of the agent** (`KAM_AGENT_FILE`, else `kam/agent.toml` under `$KOLOQ_HOME`,
  or `kamagent --file`) is read strictly. This version reads `[agent] mode = "session"` and
  `[session] idle = "5min"`; it refuses the other keys of the specification by their name.
- **A program that connected an actor to this bus serves until its process ends**
  (`os.exit`, a signal): it listens for the other programs.
- An agent that is stopped does not stop the calls between programs; the next program that
  needs it starts it again, and the programs publish their names to it again.

What this version does not do on this bus: the contract of an actor of another program is
checked at the first call (`root.UnknownMessageException`), not by `lookup`; a call to a
program that ended raises `root.ActorUnreachableException`, not yet `kam.UnreachableException`;
the roles of `[session] roles`, the signals of the bus, `watch`, and names on demand are not
there.

## An application of two packages

`examples/bakery` and `examples/kitchen` are one application: `kitchen` (a library) publishes
`kitchen.oven`, a single, and declares `kitchen.baker`, an actor pool; `bakery` (a library and a
program) declares `bakery.order`, a name on demand, and calls the oven. Their manifests are the
`[[bus.actor]]` of their `koloq.toml`, which the build deploys with their resources.

```sh
koloq build
kqvm --host --node oven   target/debug/bakery.kqx serve         # publishes `kitchen.oven`
kqvm --host --node client target/debug/bakery.kqx order bread   # bread baked for <user>
```

The bus of a session holds no host that makes actors: the name on demand and the pool are
declared and told apart by their kind (`describe`, `WrongKind`, `NoNodeException`), not
activated. `koloq test -p bakery` runs the application's programs in a session of `kam.testing`.

## Small examples

Each shows one thing, is a package that builds and has its tests, and has a README: what it
shows, how to run it, what it prints.

| Example | What it shows |
|---|---|
| `examples/hello-bus` | two programs: one publishes a `BusActor`, the other finds it and calls it (`koloq test -p hello_bus`) |

## The bench

`kam.testing` runs a test on a session of its own: real programs, each a node, and the agent
the first of them starts, in a directory the test makes (`kam.testing.session()`). The test
starts programs (`start`, `run`), kills or freezes them and the agent (`kill`, `pause`,
`kill_agent`), joins the bus itself (`bus()`), and **waits for a state, never for a delay**:
`wait_until("the agent stopped", check)` fails by saying what it waited for once its bound is
past. What a test draws by chance it draws from the session's seed (`draw`, `pick`).

`kam-bench local` plays the scenarios of tier 0 at the level N0, each as a node of its own:

```sh
koloq build
kqvm target/debug/kam-bench.kqx local                     # S01 S02 S07, a seed drawn
kqvm target/debug/kam-bench.kqx local --seed 42 S07       # one scenario, a given seed
```

| scenario | what | rules |
|---|---|---|
| S01 | the bus of the session: the agent started by the first program, killed, started again | 16.2, r. 1, 3, 9 to 11 |
| S02 | a peer of another account: the session is the user's alone; `caller()` names the user | 16.2, r. 7, 8; 7.6, r. 12 |
| S07 | the directory: an identity taken, an unknown name told from an unknown key, a publication seen at once, a withdrawal within a bound | 3.3, r. 6, 7, 16, 17 |

- **The delays are parameters**: `--wait` the bound of a wait (20 s), `--idle` the
  delay of the agent (5 s), `--limit` the bound of a scenario (3 min); a scenario reads them
  from `KAM_TEST_WAIT`, `KAM_TEST_IDLE`, and its seed from `KAM_TEST_SEED`.
- **The report** of a pass is a directory named by its date and seed, under
  `KAM_BENCH_REPORTS`, else `kam/bench` under `$KOLOQ_HOME` (`~/.koloq`), out of the
  repository: `report.txt`, `report.json` (scenario, level, machine, seed, delays, durations,
  result, measures) and the output of each scenario. A pass that fails prints the command
  that plays it again, under the same seed.
- At N0 the machine has one account: the refusal of a program of another account (S02) is
  reported `skipped`, and played by hand with a second account.

## Building and checking

```sh
tests/run_checks.sh            # every stage: toolchain, build, test, guide, smoke, bench, doc, site, licenses, commits
tests/run_checks.sh build test # some stages
tests/run_checks.sh --list     # the stages
```

The gate finds the build of `tests/koloq-build` under `${KOLOQ_HOME:-~/.koloq}/toolchains/`
(`--koloq b38` checks against another), or uses a development environment of Koloq
when one is loaded (`KOLOQ_STD_BIN` set). It runs on the machine at hand: the mesh has
no paid CI. With the toolchain on `PATH`, `koloq build`, `koloq test -p kam` and
`koloq run -p kamagent -- --version` work as in any Koloq workspace.

## The reference

The reference of `kam` and of `kam.testing` is generated from their documentation comments
(`/# ... #/`, above each symbol) by `koloq doc`, in HTML:

```sh
koloq doc -p kam            # target/doc/index.html (`--format md` for Markdown)
tests/doc/check_docs.sh     # every exported symbol has its comment
```

A symbol of the library, an exported type's member included, has a summary; a function has
one `@param` for each parameter and an `@returns` when it gives a value; a function or a type
has `@since`; `@throws` names what it raises. The gate's `doc` stage builds the reference,
fails if `koloq doc` warns, and fails if `check_docs.sh` finds a symbol without its comment.

## Contributing

Every commit is by `Koloq contributors <noreply@koloq.org>` and names no co-author and
no tool; the gate's `commits` stage checks it. Every file carries its license: a header
(`Copyright (c) 2026 Koloq contributors`, `SPDX-License-Identifier: MIT OR Apache-2.0`)
or a path of `REUSE.toml`.

## License

Licensed under either of [Apache License, Version 2.0](LICENSE-APACHE) or
[MIT license](LICENSE-MIT) at your option.
