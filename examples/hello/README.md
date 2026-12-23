# hello

**What it shows**: the smallest program that uses the `kam` library: one `program`, one
dependency.

- `src/main.kq`: the program.
- `koloq.toml`: the package, and its dependency on `kam`.

## Run it

From the root of the repository:

```sh
koloq run -p hello    # hello from kam 0.1.0
```

## Its dependencies

The dependencies as you write them in your package, [by git and tag](../../doc/guide/02-first-actor.md#a-package-that-uses-kam):

```toml
[dependencies]
kam = { git = "https://github.com/koloq-lang/kam", tag = "v0.1.0", subdir = "kam" }
```
