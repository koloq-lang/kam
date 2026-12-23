# 3. Kinds of names

Every published name has a **kind**, declared in the manifest by the key `kind`. The kind
says what the name designates, how many actors stand behind it, who makes them, and so
which verbs of the bus apply to it:

| kind | instance key | the actors behind the name | `connect` | `lookup` | `get` | `instances`, `count` |
|---|---|---|---|---|---|---|
| `single` | none | one at most, connected by a program | yes, without a key | yes | yes | no |
| `group` | yes | as many as programs connect, one per key | yes, with a key | with a key | with a key | yes |
| `on-demand` | yes | every key designates an actor, to be made at its first message by `factory`; at tier 0 no host makes it, and `get` raises `NoNodeException` | no: `get` | no: `get` | yes | no |
| `actor-pool` | never in an URL | stateless copies, to be made by `factory`, a call going to one of them; at tier 0 no host makes them, and `get` raises `NoNodeException` | no: `get` | no: `get` | yes, without a key | no |

A verb called on a name of a kind it does not apply to raises `kam.WrongKindException`: its
`kind` is the kind of the name, and its `verb` the verb to use instead. `resolve` does `get`
for a name on demand or an actor pool, `lookup` for the others: use it when your program
does not know the kind of the URL it was given. `describe` says the kind of a name, without
running any code of its package.

A fifth kind, `private`, is for nomads, which come after tier 0: a package that is not a
KAM package of nomads (a manifest without a table `[mesh]`) and declares it is refused.

## Single and group: actors your program connects

A **single** name has one actor, or none: `kam:counter`, without a key. A **group** has one
actor per instance key, `kam:house.light/kitchen`, and any number of keys. In both cases
your program creates the actor where it runs, with whatever its constructor needs, and
connects it.

Here a program connects a light per room under the group `house.light`, pages through them,
and calls one by its key. Its manifest declares three names, one of each kind your program
may declare at tier 0:

```toml
[package]
name = "house"
version = "0.1.0"
targets = ["kqx"]

[dependencies]
kam = { git = "https://github.com/koloq-lang/kam", tag = "v0.1.0", subdir = "kam" }

[resolution]
allow_global_libs = false

[resources]
dir = "."
include = ["/koloq.toml"]

# One light per room: the program connects them.
[[bus.actor]]
name = "house.light"
class = "Light"
kind = "group"

# A timer for any key, made at its first message by `factory`.
[[bus.actor]]
name = "house.timer"
class = "Timer"
kind = "on-demand"
factory = "new_timer"

# Interchangeable dimmers, as many as the load needs, made by `factory`.
[[bus.actor]]
name = "house.dimmer"
class = "Dimmer"
kind = "actor-pool"
factory = "new_dimmer"
```

```koloq
program house

import io
import kam

actor interface LightApi {
    fn room() -> string
    fn switch(on : bool) -> string
}

/# A light of the house: one per room, a group keyed by the room. #/
actor class Light extends kam.BusActor implements LightApi {
    private val where : string
    private var lit : bool = false

    fn init(where : string) {
        self.where = where
    }

    fn room() -> string {
        return self.where
    }

    fn switch(on : bool) var -> string {
        self.lit = on
        if on {
            return "the light of the {self.where} is on"
        }
        return "the light of the {self.where} is off"
    }
}

actor interface TimerApi {
    fn set(minutes : int32)
}

/# A timer for any key: made on demand where a host makes actors. #/
actor class Timer extends kam.BusActor implements TimerApi {
    private val what : string

    fn init(what : string) {
        self.what = what
    }

    fn set(minutes : int32) {
    }
}

/# The factory of a name on demand: it is given the instance key. #/
fn new_timer(key : string) -> Timer {
    return spawn<Timer>(key)
}

actor interface DimmerApi {
    fn level(percent : int32) -> int32
}

/# A dimmer of the pool: stateless copies under one name. #/
actor class Dimmer extends kam.BusActor implements DimmerApi {
    fn level(percent : int32) -> int32 {
        return percent
    }
}

fn new_dimmer() -> Dimmer {
    return spawn<Dimmer>()
}

fn main() -> int32 {
    val bus : kam.Bus = kam.open(kam.Scope.PROCESS)

    // A group: one instance per key, connected by the program.
    for var room in ["kitchen", "hall", "porch"] {
        _ = bus.connect<LightApi>(spawn<Light>(room), kam.url("house.light", room))
    }
    io.println("{bus.count("kam:house.light")} lights")
    var page = bus.instances<LightApi>("kam:house.light", "", 2)
    while true {
        for var light in page.items {
            val room : string = await light.room()
            io.println("  {room}")
        }
        if page.next == "" {
            break
        }
        page = bus.instances<LightApi>("kam:house.light", page.next, 2)
    }
    val hall : LightApi = bus.lookup<LightApi>(kam.url("house.light", "hall"))
    val said : string = await hall.switch(true)
    io.println(said)

    // The verb goes with the kind: the exception says which to use.
    try {
        _ = bus.lookup<LightApi>("kam:house.light")
    } catch (e : kam.WrongKindException) {
        io.println("lookup of a {e.kind} without a key: {e.message}")
    }
    try {
        _ = bus.lookup<TimerApi>(kam.url("house.timer", "oven"))
    } catch (e : kam.WrongKindException) {
        io.println("lookup of an {e.kind} name: use {e.verb}")
    }

    // On demand and actor pool: declared, described; no host makes their actors at tier 0.
    for var url in [kam.url("house.timer", "oven"), "kam:house.dimmer"] {
        val info : struct kam.NameInfo = bus.describe(url)
        try {
            _ = bus.resolve<TimerApi>(url)
        } catch (e : kam.NoNodeException) {
            io.println("'{info.name}' is {info.kind}: {e.message}")
        }
    }
    return 0
}
```

It prints:

<!-- guide: output -->
```text
3 lights
  hall
  kitchen
  porch
the light of the hall is on
lookup of a group without a key: lookup does not apply to 'kam://process/default/house.light': the name 'house.light' is a group: give a key, or use instances
lookup of an on-demand name: use get
'house.timer' is on-demand: no host of this bus makes the actors of 'house.timer', a name on demand
'house.dimmer' is actor-pool: no host of this bus makes the actors of 'house.dimmer', an actor pool
```

What to see in it:

- **The key is the identity of an instance**: `kam.url("house.light", room)` builds the URL,
  escaping the key and putting it in the Unicode form NFC; a key is any text, not empty, of
  512 bytes at most. An URL written by hand with a key outside these rules is refused
  (`InvalidUrlException`). A single name has no key: a key
  on it, or a group without one, raises `WrongKindException`.
- **The constructor is yours**: a `BusActor` your program connects is created by `spawn`,
  with the arguments its `init` takes (`spawn<Light>(room)`).
- **`instances` gives pages**, in the order of the keys: give `page.next` as `after` for the
  next page, until it is empty; the last argument is the size of a page (100 by default,
  1000 at most). `count` is the number of instances now: it may have changed when you read it.
- **Hold the page by `var page = ...`**: the build of Koloq this version is checked with
  refuses the type written out, `struct kam.Page<LightApi>`, with an error that says the
  type does not go in a place of the same type.

## On demand and actor pool: actors a host makes

These two kinds are for actors a host makes, not your program; **at tier 0 there is no such
host**, so what follows says how they are declared and what they will do, and the end of
the section what you get from them now.

A name **on demand** designates an actor for every key: `kam:bakery.order/ada` is the order
of the customer `ada`, whether or not anyone has called it yet. Nobody connects it: a host
is to make it at its first message, by the function `factory` names, and the caller only
does `get`.

An **actor pool** is a set of stateless copies under one name, for work that any copy can
do. It is held by a reference to the name, never to a copy (`get`, without a key); each
call goes to one of the copies, in no particular order, and with no affinity to a caller or
a key. Work that must go to one key goes to a name on demand or a group, whose actor may
itself call the pool.

The function `factory` names returns one actor of the class; a host calls it, so at tier 0
it is compiled and declared but not called. For a name on demand it takes
the instance key, `fn (key : string) -> TheClass`, as `new_timer` above: the actor is made for that key.
For an actor pool, whose copies have no key in an
URL, it takes no argument, `fn () -> TheClass`:

<!-- guide: excerpt examples/kitchen/src/lib.kq -->
```koloq
/# A baker of the pool. #/
export actor class Baker extends kam.BusActor implements BakerApi {
    fn knead(flour : int32) -> string {
        return "{flour} g of dough"
    }
}

/# The factory the manifest names for the pool: one baker. #/
export fn new_baker() -> Baker {
    return spawn<Baker>()
}
```

**At tier 0, no host makes these actors.** A host is what makes and places actors, and the
bus of a session has none: the names on demand and the actor pools are declared, the
directory knows them and their kind (`describe`), and the verbs tell them apart
(`WrongKindException`); but `get` raises `kam.NoNodeException`, which says that no host of
the bus makes their actors. Declare them now, and they are served once your package runs
where a host makes actors.

## An application of two packages

The examples `kitchen` and `bakery` of the repository are one application on the bus of the
session, with three names: a single, an actor pool and a name on demand. `kitchen`, a
library, publishes an oven, a single, and declares a pool of bakers:

<!-- guide: excerpt examples/kitchen/koloq.toml -->
```toml
# One oven for the whole session: a single.
[[bus.actor]]
name = "kitchen.oven"
class = "Oven"
kind = "single"

# The bakers of the kitchen: an actor pool, declared. A host that makes actors (a node of a
# cluster) creates them by `factory`; the bus of a session has none.
[[bus.actor]]
name = "kitchen.baker"
class = "Baker"
kind = "actor-pool"
factory = "new_baker"
```

`bakery`, a library and a program, declares the orders on demand, one per customer. Its manifest is shown as you would write it in your package, with its dependencies [by git and tag](02-first-actor.md#a-package-that-uses-kam).

<!-- guide: excerpt examples/bakery/koloq.toml -->
```toml
[dependencies]
kam = { git = "https://github.com/koloq-lang/kam", tag = "v0.1.0", subdir = "kam" }
kitchen = { git = "https://github.com/koloq-lang/kam", tag = "v0.1.0", subdir = "examples/kitchen" }
# ...
# An order exists for the customer that gives its key (`kam:bakery.order/ada`), made on
# demand by `factory` where a host makes actors.
[[bus.actor]]
name = "bakery.order"
class = "Order"
kind = "on-demand"
factory = "new_order"
```

Each package deploys its own manifest with its resources, and the bus reads the names of
every package of the program: the program `bakery` publishes `kitchen.oven`, a name of the
package `kitchen`, because its class is the class that package declares.

<!-- guide: excerpt examples/bakery/src/main.kq -->
```koloq
        val bus : kam.Bus = kam.open()
        if args[1] == "serve" {
            val oven : kitchen.Oven = spawn<kitchen.Oven>()
            _ = bus.connect<kitchen.OvenApi>(oven, "kam:kitchen.oven")
            io.println("the oven is on the bus {bus.name()}")
            // The program has published a name: it serves until it is stopped.
            return 0
        }
        val oven : kitchen.OvenApi = bus.lookup<kitchen.OvenApi>("kam:kitchen.oven")
        val baked : string = await oven.bake(args[2])
        io.println(baked)
```

From the root of the repository:

```sh
koloq build
kqvm --host --node oven   target/debug/bakery.kqx serve         # publishes `kitchen.oven`
kqvm --host --node client target/debug/bakery.kqx order bread   # bread baked for <you>
```
