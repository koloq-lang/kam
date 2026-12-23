<!-- description: Install the Koloq Actor Mesh (KAM): the Koloq toolchain it needs, the library kam as a dependency of your package, and the agent kamagent. -->

# Install KAM

KAM is a Koloq workspace: a library, `kam`, and its agent, `kamagent`. It needs nothing
but Koloq: no service to install, no cluster.

## 1. Koloq

KAM @@VERSION@@ needs Koloq `1.0.0-rc.3`, not published yet. Until it is, build Koloq from
the `main` branch of its repository,
[koloq-lang/koloq](https://github.com/koloq-lang/koloq), as its
[`doc/BUILDING.md`](https://github.com/koloq-lang/koloq/blob/main/doc/BUILDING.md) says
(macOS, Linux and Windows), and put its tools on the `PATH`.

Once it is published, install it with the Koloq installer (Linux and macOS):

```sh
curl -fsSL https://koloq.org/install.sh | sh -s -- --version <build>
```

Add `--no-use` to install it beside another build without making it the default. The other
ways to install Koloq, Windows included, are on [koloq.org](@@KOLOQ@@install/).

## 2. The library, in your package

Add `kam` to the dependencies of your package, from the public repository. Until its tag
`@@TAG@@` is published, take it from the branch `main`:

```sh
koloq add kam --git @@REPOSITORY@@ \
    --branch main --subdir kam
```

Once the tag is published, take that version:

```sh
koloq add kam --git @@REPOSITORY@@ \
    --tag @@TAG@@ --subdir kam
```

which writes in its `koloq.toml`:

```toml
[dependencies]
kam = { git = "@@REPOSITORY@@", tag = "@@TAG@@", subdir = "kam" }
```

Then `import kam` in your code: `kam.version()` gives `@@VERSION@@`.

## 3. The agent

The first program that opens the bus of a session starts the agent, `kamagent`: the program
named by `KAM_AGENT` (a `.kqx`, or a command), else `kamagent.kqx` beside the program, else
`kamagent` on the `PATH`. Build it from the repository:

```sh
git clone @@REPOSITORY@@ kam
cd kam
koloq build
export KAM_AGENT="$PWD/target/debug/kamagent.kqx"
```

The same build gives the examples: `target/debug/session.kqx` is the example of two programs
on the bus of a session, which the [examples](examples/index.html) describe.

## Check it

In the clone:

```sh
koloq run -p kamagent -- --version    # kamagent @@VERSION@@
```

Next: [the guide](guide/index.html), from your first actor on the bus.
