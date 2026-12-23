# bakery

**What it shows**: an application of two packages, `kitchen` (a library) and `bakery` (a
library and a program), on the bus of the session: one program publishes the oven of the
kitchen, another orders bread from it, an order per customer, made on demand.

- `src/lib.kq`, `src/main.kq`: the orders and the program, in its two roles: `serve` and `order`.
- `koloq.toml`: the names `bakery.order` and the dependencies on `kam` and
  [`kitchen`](../kitchen/README.md).

## Run it

From the root of the repository, each program a node of its own:

```sh
koloq build
kqvm --host --node oven   target/debug/bakery.kqx serve &
kqvm --host --node client target/debug/bakery.kqx order bread   # bread baked for <user>
```

## Its tests

```sh
koloq test -p bakery
```

## Its dependencies

The dependencies as you write them in your package, [by git and tag](../../doc/guide/02-first-actor.md#a-package-that-uses-kam):

```toml
[dependencies]
kam = { git = "https://github.com/koloq-lang/kam", tag = "v0.1.0", subdir = "kam" }
kitchen = { git = "https://github.com/koloq-lang/kam", tag = "v0.1.0", subdir = "examples/kitchen" }
```
