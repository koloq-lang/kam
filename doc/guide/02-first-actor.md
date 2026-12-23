# 2. Your first actor on the bus

An actor goes on the bus in four steps:

1. its **contract**, an `actor interface`: what other programs may call;
2. its **class**, which extends `kam.BusActor` and implements the contract;
3. its **name**, declared in the manifest of its package (`[[bus.actor]]`);
4. its **connection**: the program creates the actor with `spawn`, then connects it to a bus
   under its name. From then on the actor is reachable by that name.

This chapter does it first on the bus of a process, which needs nothing but your program,
then on the bus of your session, where two programs talk.

## A package that uses KAM

The library `kam` is not in a registry yet: your package depends on it by git and tag,
from the repository of KAM, and `subdir` names the package of the repository that is the
library. The examples of the repository depend on `kam` by a path instead, so that they are
tested against the current code: copy the dependency as it is written here and in their pages,
not the path. Until the tag `v0.1.0` is published, write `branch = "main"` in place of
`tag = "v0.1.0"`. The package `counter`:

```text
counter/
  koloq.toml
  src/main.kq
```

Its manifest, `counter/koloq.toml`:

```toml
[package]
name = "counter"
version = "0.1.0"
targets = ["kqx"]

[dependencies]
kam = { git = "https://github.com/koloq-lang/kam", tag = "v0.1.0", subdir = "kam" }

[resolution]
allow_global_libs = false

# The package deploys its manifest with its resources: KAM reads the names from it.
[resources]
dir = "."
include = ["/koloq.toml"]

# The names the package publishes.
[[bus.actor]]
name = "counter"
class = "Counter"
kind = "single"
```

And its program, `counter/src/main.kq`:

```koloq
program counter

import io
import kam

/# What other programs know of a counter: its contract. #/
actor interface CounterApi {
    fn add(n : int32) -> int32
    fn total() -> int32
}

/# A counter, on the bus. #/
actor class Counter extends kam.BusActor implements CounterApi {
    private var sum : int32 = 0

    fn add(n : int32) var -> int32 {
        self.sum = self.sum + n
        return self.sum
    }

    fn total() -> int32 {
        return self.sum
    }
}

fn main() -> int32 {
    val bus : kam.Bus = kam.open(kam.Scope.PROCESS)

    // Publish: the program creates its actor, then connects it under its declared name.
    val counter : Counter = spawn<Counter>()
    _ = bus.connect<CounterApi>(counter, "kam:counter")

    // Find, then call: by the name, through the contract.
    val found : CounterApi = bus.lookup<CounterApi>("kam:counter")
    _ = await found.add(2)
    val sum : int32 = await found.add(3)
    io.println("the total is {sum}, at {kam.url_of(found)}")

    val info : struct kam.NameInfo = bus.describe("kam:counter")
    io.println("'{info.name}' is a {info.kind} name of the package {info.package}")

    // Withdraw: nobody holds the name any more.
    bus.disconnect("kam:counter")
    try {
        _ = bus.lookup<CounterApi>("kam:counter")
    } catch (e : kam.UnknownIdentityException) {
        io.println("withdrawn: {e.message}")
    }
    return 0
}
```

Run it from `counter/` with `koloq run`. It prints:

<!-- guide: output -->
```text
the total is 5, at kam://process/default/counter
'counter' is a single name of the package counter
withdrawn: nobody holds the single name 'counter'
```

The build also warns `koloq.toml: [bus] has no effect`: the build of Koloq this version of
KAM is checked with does not know the table yet, and leaves it to KAM, which reads it from
the deployed manifest. This is why the package deploys its own `koloq.toml` with its
resources (`[resources]`): without it, KAM knows no name of the package, and `connect`
raises `NameMismatchException`.

## The manifest: `[[bus.actor]]`

A name is published only if the package of the actor declares it. Each element of
`[[bus.actor]]` declares one name:

| key | what it says |
|---|---|
| `name` | the published name: segments of lowercase ASCII letters, digits, `_` and `-`, each starting with a letter, joined by dots (`counter`, `kitchen.oven`); 128 characters at most |
| `class` | the actor class, relative to the module of the package (`Oven`, `web.Gateway`) |
| `kind` | `"single"`, `"group"`, `"on-demand"`, `"actor-pool"` (chapter 3); `"private"` is for nomads only, after tier 0 |
| `factory` | the function that makes one actor: for a name on demand `fn (key : string) -> TheClass`, given the instance key; for an actor pool `fn () -> TheClass` |

A class has one name, and a name one class. KAM reads the manifest when the bus is opened:
a key it does not know, a missing `name`, `class` or `kind`, a kind that is not one of
these, a name declared twice by the packages of one program, are refused by
`BusUnavailableException`, whose message names the package, and the line when there is
one. In this version KAM accepts, without using them, the keys `handover`, `prepare`,
`handover_parallel` and `expose`, which come with later tiers; and it does not check
`factory` yet (present where it has no use, or missing where it is needed).

Name your published names after your package (`kitchen.oven`, `bakery.order`): the names of
all the packages of a program, and of all the programs of a bus, share one directory.

## Opening a bus

```koloq
module guide_open

import kam

/# The two buses of tier 0. #/
fn both() -> array<kam.Bus> {
    val mine : kam.Bus = kam.open(kam.Scope.PROCESS)    // `process`: this program alone
    val session : kam.Bus = kam.open()                  // `local`: the programs of my session
    return [mine, session]
}
```

`kam.open()` gives the bus of the place the program runs in: at tier 0, the bus of the
user's session (`kam.Scope.SESSION`). There is never a silent fallback to the bus of the
process: a program that cannot join the session gets `kam.BusUnavailableException`, whose
message says why.

A `Bus` is not built and not sent in a message: a program gets it from `kam.open`, an actor
from `self.bus()`, the bus it is connected to.

## The verbs of the bus

Every verb takes an **actor URL**. In your code it is relative: `kam:counter`, or with an
instance key, `kam:light/kitchen`. Build one with `kam.url(name)` or `kam.url(name, key)`,
which checks the name and escapes the key: never join strings to make an URL. The absolute
form, `kam://process/default/counter`, names the bus and the namespace as well; it is the
form to keep or to hand over, and `kam.url_of(reference)` gives it.

| verb | what it does |
|---|---|
| `connect<I>(actor, url)` | gives the identity `url` to an actor your program created; returns it as an `I` |
| `disconnect(url)` | withdraws that identity; the actor goes on, but is no longer reachable by the bus |
| `lookup<I>(url)` | asks the directory for a single actor, or for the instance of a group its key names |
| `get<I>(url)` | makes a reference from an identity: the verb of the names on demand and of the actor pool |
| `resolve<I>(url)` | `get` or `lookup`, by the kind of the name: for an URL whose kind you do not know |
| `instances<I>(url)`, `count(url)` | the instances of a group, by pages, and their number |
| `describe(url)` | what the directory says of a name: its kind, its package |
| `name()`, `scope()`, `caller()` | the name of the bus, its scope, and the caller it acts as |

`I` is always an `actor interface`. A reference is typed by the contract, never by the
class: the program that calls depends on the contract only.

`connect` refuses, by an exception that says why, a name that is not the one the manifest
declares for the class (`NameMismatchException`), an identity another actor holds
(`IdentityTakenException`), an actor already connected (`AlreadyConnectedException`), a
class that does not implement `I` (`ContractNotImplementedException`), and a name whose kind
does not take `connect` (`WrongKindException`, chapter 3).

## On the bus of your session

Two programs of yours talk on the bus `local`. The example `session` of the repository is
one program that plays both parts: `serve` publishes a greeter, any other argument calls
it. Its manifest declares the name:

<!-- guide: excerpt examples/session/koloq.toml -->
```toml
# The package deploys its manifest: the bus reads the published names from it.
[resources]
dir = "."
include = ["/koloq.toml"]

[[bus.actor]]
name = "greeter"
class = "Greeter"
kind = "single"
```

Its actor reads who calls it (chapter 4):

<!-- guide: excerpt examples/session/src/main.kq -->
```koloq
actor interface GreeterApi {
    fn greet(name : string) -> string
}

actor class Greeter extends kam.BusActor implements GreeterApi {
    fn greet(name : string) -> string {
        return "hello {name}, from the session of {self.caller().principal}"
    }
}
```

And its main program opens the bus of the session, then publishes or calls:

<!-- guide: excerpt examples/session/src/main.kq -->
```koloq
    try {
        val bus : kam.Bus = kam.open()
        if args[1] == "serve" {
            val greeter : Greeter = spawn<Greeter>()
            _ = bus.connect<GreeterApi>(greeter, "kam:greeter")
            io.println("greeter is on the bus {bus.name()}")
            // The program has published a name: it serves until it is stopped.
            return 0
        }
        val greeter : GreeterApi = bus.lookup<GreeterApi>("kam:greeter")
        val said : string = await greeter.greet(args[1])
        io.println(said)
    } catch (e : kam.BusUnavailableException) {
        io.eprintln("session: {e.message}")
        return 1
    } catch (e : kam.UnknownIdentityException) {
        io.eprintln("session: nobody serves 'greeter' in this session: start `session serve` first")
        return 1
    }
```

The code is the code of the bus of a process; only `kam.open()` changed. Run it from the
root of the repository:

```sh
koloq build
kqvm --host --node greeter target/debug/session.kqx serve &   # publishes `greeter`
kqvm --host --node caller  target/debug/session.kqx Ada       # hello Ada, from the session of <you>
```

What happens:

- **Each program is a node of the virtual machine**, started with `kqvm --host --node NAME`,
  the name being its own in the session (`greeter`, `caller`). `koloq run` starts no node:
  a program started by it gets `BusUnavailableException`, which says so.
- **The first program that opens the bus starts the agent** of your session, `kamagent`, as
  the node `kamagent`. The agent holds the directory of the names, and stops by itself once
  no program uses it (chapter 5). The program starts the agent `KAM_AGENT` names, else the
  `kamagent.kqx` built beside the program, else `kamagent` on the `PATH`: a program of a
  package built outside the KAM repository names it, `KAM_AGENT=<the absolute path of
  kam/target/debug/kamagent.kqx>`.
- **`connect` publishes the name** in the directory of the session; `lookup` in the other
  program finds it there, and gives a reference to the actor of the first program.
- **The call goes straight from one program to the other**, on a local socket; it does not
  pass through the agent.
- **A program that connected an actor to this bus serves until its process ends**, even
  once `main` has returned: stop it with a signal, or `os.exit`. When it ends, its names are
  withdrawn, and a `lookup` of them raises `UnknownIdentityException`.

Two programs of the session cannot hold one identity: the second `connect` raises
`IdentityTakenException`.
