# kitchen

**What it shows**: a library of actors that an application uses: the package `kitchen` is
the first of the two of the example [`bakery`](../bakery/README.md), which publishes the
oven of the kitchen on the bus.

- `src/lib.kq`: the actors of the kitchen and their contracts.
- `koloq.toml`: the package, the names it declares, and its dependency on `kam`.

It has no program of its own: build it with the rest of the repository (`koloq build`).

## Its dependencies

The dependencies as you write them in your package, [by git and tag](../../doc/guide/02-first-actor.md#a-package-that-uses-kam):

```toml
[dependencies]
kam = { git = "https://github.com/koloq-lang/kam", tag = "v0.1.0", subdir = "kam" }
```
