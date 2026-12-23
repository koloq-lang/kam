# 1. KAM and tier 0

## What KAM is

In a Koloq program, actors find each other by the references `spawn` gives, and call each
other with `await`. The Koloq Actor Mesh, KAM, lets the actors of **several programs, and
later of several machines**, find, call and supervise one another the same way: an actor
calls an actor of another program through an `actor interface`, with `await`, as if it were
in its own program.

What makes this possible is the **bus**: a directory of published names, and the links
between the programs that publish and call them. A program opens a bus, puts some of its
actors on it under names, and reaches the actors other programs put there.

KAM is a library, `kam`, and a few programs:

| part | what it is |
|---|---|
| `kam` | the library: `import kam`; and the bench of tier 0, `import kam.testing` |
| `kamagent` | the agent: one per user's session at tier 0, holding the directory of its bus |
| `kam-bench` | the benches: `kam-bench local` plays the scenarios of tier 0 on your machine |

## Three kinds of actor

The base class of an actor class says what KAM may do with it:

| base class | what it is | tier |
|---|---|---|
| `Actor` | an actor of Koloq: KAM changes nothing for it | – |
| `kam.BusActor` | an actor other programs can reach: it is published under a name, and called through its contracts, the `actor interface`s it implements | 0 |
| `kam.Nomad` | an actor KAM may put to sleep, move to another machine and bring back | 2 |

A `BusActor` is ordinary Koloq: it may hold files, sockets, native resources. You publish
it, and nothing else in its code changes.

## The tiers

KAM comes in four tiers. Each one is usable alone and contains the ones before it:

| tier | what it gives |
|---|---|
| **0** | **the bus on one machine**: Koloq programs of one user that talk to each other without a cluster |
| 1 | the distributed application on several machines: the cluster, fixed placement, the directory, security |
| 2 | the durable nomad: the KAM package, the services, the image of an actor, its recovery after a failure |
| 3 | the capture of an actor on an `await`, and its migration while it runs |

A version of KAM refuses what its tier does not do, with an error that says so, with one
exception: a few keys of the manifest that belong to later tiers (`handover`, `prepare`,
`handover_parallel`, `expose`) are accepted and not used yet, as chapter 2 says.

## What tier 0 gives

- **`BusActor` only**: no cluster and no nomad.
- **Two buses** you can open:
  - the bus of the **process**, `kam.open(kam.Scope.PROCESS)`, named `process`: the actors
    of your program alone, without an agent. It is the bus your unit tests run on;
  - the bus of your **session**, `kam.open()`, named `local`: the programs of one user on
    one machine, without a cluster, an administrator nor a certificate, with nothing
    installed but Koloq.
- **Names declared in the manifest** of the package (`[[bus.actor]]`), each of a kind:
  `single`, `group`, `on-demand`, `actor-pool` (chapter 3).
- **Calls that go straight from one program to the other**: the agent of the session holds
  the directory of names, and no message passes through it.
- **The identity of a peer given by the system**: on the bus of a session, the caller of a
  message from another program is the user the system names for that program
  (chapter 4). The directory of the session is the user's alone.
- **The agent started on demand**: the first program that opens the bus of the session
  starts the agent, `kamagent`, which stops by itself once no program uses it (chapter 5).
- **The bench**: `kam.testing` runs real programs and their agent in a test, and
  `kam-bench local` plays the scenarios of tier 0 (chapter 6).
- **Measures, health and a journal**, in the formats of Koloq's own modules (chapter 7).
- **Interfaces to the bus for other languages**, JSON-RPC and MCP, on the socket of the
  session.

A third bus, that of a **cluster** (`kam.Scope.CLUSTER`, and `kam.open()` on a machine that
is part of one), comes with tier 1: this version raises `BusUnavailableException` for it.

## What this version does not do yet

This version of KAM is tier 0 under way. These parts of tier 0 are not there yet; each
chapter says what it means for you:

- the measures of the runtime, and `/metrics`, `/livez`, `/readyz` (chapter 7);
- the JSON-RPC and MCP interfaces of the bus;
- the manifest table `[[bus.actor]]` is read by KAM from the manifest a package deploys
  with its resources: the build of Koloq named by this repository warns that the table has
  no effect, and does not check it (chapter 2);
- the contract of an actor of another program is checked at the first call, not when the
  reference is made;
- a call to a program that ended raises `root.ActorUnreachableException`, not yet
  `kam.UnreachableException` (chapter 4);
- a program on the bus of the session must be started as a node of the virtual machine,
  `kqvm --host --node NAME` (chapter 2);
- the roles of the session (which programs of the session may call which names), the
  signals of the bus (messages an actor emits to whoever subscribed), `watch` (being told
  when an actor ends), and the actors of a name on demand or of an actor pool, which no host
  of the session makes yet (chapter 3).
