# hello-bus

**What it shows**: two programs of one user on the bus of the session. One publishes an
actor, a `kam.BusActor`, under a name its manifest declares; the other finds it by that name
and calls it, as it would call an actor of its own.

- `src/lib.kq`: the actor, `Echo`, and its contract, `EchoApi`.
- `src/main.kq`: the program, in its two roles: `publish` (`kam.open()`, `spawn`,
  `bus.connect`) and `call` (`bus.lookup`, then `await`).
- `koloq.toml`: the name `hello.echo`, a single, in `[[bus.actor]]`.

## Run it

From the root of the repository, each program a node of its own:

```sh
koloq build
kqvm --host --node echo   target/debug/hello_bus.kqx publish &    # hello.echo is on the bus local
kqvm --host --node caller target/debug/hello_bus.kqx call hello   # echo: hello
```

- `publish` prints `hello.echo is on the bus local`, then serves until it is stopped
  (`kill %1`).
- `call hello` prints `echo: hello` and ends with 0. With nobody publishing, it ends with 1
  and says on its error output that nobody serves `hello.echo` in this session.
- The first of the two to open the bus starts the agent of the session, `kamagent`, which
  stops by itself a while after both have ended.

## Its tests

```sh
koloq test -p hello_bus
```

They run the two programs in a session of `kam.testing`, and the test joins the bus itself:
the name is declared, nobody publishes it at first, one program publishes and the other calls,
and the name goes away with the program that published it.

## Its dependencies

The dependencies as you write them in your package, [by git and tag](../../doc/guide/02-first-actor.md#a-package-that-uses-kam):

```toml
[dependencies]
kam = { git = "https://github.com/koloq-lang/kam", tag = "v0.1.0", subdir = "kam" }
```
