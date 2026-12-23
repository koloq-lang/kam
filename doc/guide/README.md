# The KAM guide

This guide is for a Koloq developer who meets the Koloq Actor Mesh (KAM) for the first time.
It goes from what KAM is to a program of yours whose actors are called by other programs,
then to its tests and to what you can observe of it. It describes **tier 0**, the first
tier of KAM: programs of one user, on one machine, that call one another's actors.

You need to know Koloq: its actors (`actor class`, `spawn`, `await`), its `actor interface`s,
its packages and their `koloq.toml`. Nothing else is assumed.

## The chapters

Read them in order the first time; each one leans on the ones before it.

| chapter | what you learn |
|---|---|
| [1. KAM and tier 0](01-kam-and-tier-0.md) | what KAM is, its tiers, what tier 0 gives and what this version of KAM does not do yet |
| [2. Your first actor on the bus](02-first-actor.md) | declare a `BusActor` in the manifest, publish it, find it and call it; first on the bus of a process, then on the bus of your session |
| [3. Kinds of names](03-kinds-of-names.md) | `single`, `group`, the names on demand, the actor pool; which verb goes with which |
| [4. The caller and the failures](04-caller-and-failures.md) | `caller()`, the exceptions of a call and of the bus, `DegradedReason` and the refusal for overload |
| [5. The agent, `kamagent`](05-kamagent.md) | the agent of your session: how it starts and stops, its file, its directory, its options |
| [6. Testing](06-testing.md) | tests on the bus of a process, tests of several programs with `kam.testing`, and `kam-bench local` |
| [7. Measures, health and the journal](07-observing.md) | the measures, `/metrics`, `/livez`, `/readyz` and the journal at tier 0 |

## The Koloq version

KAM 0.1.0 needs Koloq `1.0.0-rc.3`, not published yet. Until it is, build Koloq from the
`main` branch of [koloq-lang/koloq](https://github.com/koloq-lang/koloq), as its
[`doc/BUILDING.md`](https://github.com/koloq-lang/koloq/blob/main/doc/BUILDING.md) says.
Once it is published, KAM is built and checked with that build, the one named in
`tests/koloq-build` of this repository; install it beside any other, without making it the
default:

```sh
curl -fsSL https://koloq.org/install.sh | sh -s -- --version <build> --no-use
koloq --version
```

Every command of this guide (`koloq`, `kqvm`) is that Koloq's, on your `PATH`.

## The code of this guide

Every block of Koloq in this guide is either a whole file that builds as it is written, or
an excerpt of one of the example programs of the repository (`examples/`), which the build
of the repository compiles. The output a page shows for a program is the output that
program prints. The gate checks all of it:

```sh
tests/run_checks.sh guide
```

`tests/guide/check_guide.sh` says how: an excerpt is marked in the page's source by a
comment that names its file, and a block of output by a comment too.
