# session

**What it shows**: two programs of one user that talk on the bus of the session, without a
cluster. One publishes a name and serves; the other calls it.

- `src/main.kq`: the program, in its two roles: `serve` and a name to greet.
- `koloq.toml`: the package, and its dependency on `kam`.

## Run it

From the root of the repository, each program a node of its own:

```sh
koloq build
kqvm --host --node greeter target/debug/session.kqx serve &   # greeter is on the bus local
kqvm --host --node caller  target/debug/session.kqx Ada       # hello Ada, from the session of <user>
```

The first of the two to open the bus starts the agent of the session, `kamagent`, which
stops by itself a while after both have ended.

## Its dependencies

The dependencies as you write them in your package, [by git and tag](../../doc/guide/02-first-actor.md#a-package-that-uses-kam):

```toml
[dependencies]
kam = { git = "https://github.com/koloq-lang/kam", tag = "v0.1.0", subdir = "kam" }
```
