# 4. The caller and the failures

## Who calls: `caller()`

In the handling of a message, a `BusActor` reads who sent it with `self.caller()`, without
an argument: the runtime establishes the caller, and nobody makes one up nor changes it. It
is a `kam.Caller`, whose fields that do not apply are empty:

| field | what it is |
|---|---|
| `kind` | `ACTOR`, `PROGRAM` (a main program, a tool, a test), `CLIENT`, `OPERATOR` or `RUNTIME` (a timer, a hook) |
| `principal` | whom the caller acts for: at tier 0, the user of the system |
| `namespace` | the namespace of the sender: `default` at tier 0 |
| `actor` | the absolute URL of the actor that sends, when it has one |
| `package` | the package of the code that sends |
| `node` | the node the message leaves from |
| `application`, `signer`, `level`, `user`, `user_namespace` | what a cluster adds, from tier 1: empty at tier 0 |

**On the bus of your session**, the caller of a message that comes from another program is
that program, `kind = PROGRAM`, acting for **the user the system names** for the process at
the other end of the local socket. That is all tier 0 proves of it: its `package`, `node`
and `actor` are empty. This is why the greeter of chapter 2 can say whose session it serves:

<!-- guide: excerpt examples/session/src/main.kq -->
```koloq
        return "hello {name}, from the session of {self.caller().principal}"
```

The directory of the session is the user's alone, and a program of another account is
refused: every caller you see on this bus is you. Without a file of roles (which this
version does not read yet), every program of the session may call every name of it.

**On the bus of a process**, the caller is the actor of your program that sends, by its URL
when it is connected, or `PROGRAM` for the main program. A program reads the caller it is
for others with `bus.caller()`.

Two more things a `BusActor` reads of the message it handles:

- `self.message_id()`: the identifier of the call, 32 hexadecimal digits, the same for the
  whole handling and different for every message. It is the **idempotency key** of a
  handling that has an effect outside the actor (a payment, a mail): when a call may have
  been handled but its caller does not know (below), the caller sends it again, and the key
  lets the handling see it already did the work.
- `self.trace_id()`: the identifier of the trace the message is part of, empty outside one.

A class that overrides `onBeforeMessage` calls `super.onBeforeMessage(method)` first: in
this version, it is there that the call identifier of a message is renewed.

## An example

A desk answers questions and says who asked; a clerk, another actor of the program, asks the
desk in its turn; and the desk refuses a question too long for it, for overload:

```toml
[package]
name = "desk"
version = "0.1.0"
targets = ["kqx"]

[dependencies]
kam = { git = "https://github.com/koloq-lang/kam", tag = "v0.1.0", subdir = "kam" }

[resolution]
allow_global_libs = false

[resources]
dir = "."
include = ["/koloq.toml"]

[[bus.actor]]
name = "desk"
class = "Desk"
kind = "single"

[[bus.actor]]
name = "desk.clerk"
class = "Clerk"
kind = "group"
```

```koloq
program desk

import io
import kam

actor interface DeskApi {
    fn ask(question : string) -> string
}

actor interface ClerkApi {
    fn forward(question : string) -> string
}

/# The help desk: it says who asked, and refuses a question too long for it. #/
actor class Desk extends kam.BusActor implements DeskApi {
    fn ask(question : string) -> string {
        if question.len() > 20 {
            // Refused before any effect: the caller may send it again after the delay.
            kam.overloaded(500)
        }
        val who : struct kam.Caller = self.caller()
        var asker : string = "{who.kind}"
        if who.actor != "" {
            asker = "{asker} {who.actor}"
        }
        return "'{question}', asked by {asker}"
    }
}

/# A clerk: an actor of the program, which asks the desk in its turn. #/
actor class Clerk extends kam.BusActor implements ClerkApi {
    fn forward(question : string) -> string {
        val desk : DeskApi = self.bus().lookup<DeskApi>("kam:desk")
        val answer : string = await desk.ask(question)
        return answer
    }
}

fn main() -> int32 {
    val bus : kam.Bus = kam.open(kam.Scope.PROCESS)
    _ = bus.connect<DeskApi>(spawn<Desk>(), "kam:desk")
    _ = bus.connect<ClerkApi>(spawn<Clerk>(), kam.url("desk.clerk", "ann"))

    // The main program asks: its caller is a program.
    val desk : DeskApi = bus.lookup<DeskApi>("kam:desk")
    val direct : string = await desk.ask("where?") within 2000
    io.println(direct)

    // An actor asks: its caller is that actor, by its URL.
    val clerk : ClerkApi = bus.lookup<ClerkApi>(kam.url("desk.clerk", "ann"))
    val forwarded : string = await clerk.forward("when?")
    io.println(forwarded)

    // A refusal for overload: nothing was handled, and the exception says when to try again.
    try {
        _ = await desk.ask("why is the sky blue?!")
    } catch (e : kam.ServiceDegradedException) {
        io.println("refused, {e.reason}: try again in {e.retry_after_ms} ms")
    }

    // An identity nobody holds: the exception names it.
    try {
        _ = bus.lookup<ClerkApi>(kam.url("desk.clerk", "bob"))
    } catch (e : kam.UnknownIdentityException) {
        io.println("no clerk: {e.target}")
    }
    return 0
}
```

It prints:

<!-- guide: output -->
```text
'where?', asked by PROGRAM
'when?', asked by ACTOR kam://process/default/desk.clerk/ann
refused, OVERLOADED: try again in 500 ms
no clerk: kam://process/default/desk.clerk/bob
```

`within 2000` bounds the wait of a call to two seconds, seen from the caller: past it, the
caller gets `ActorTimeoutException`, and the handling may still take place.

## The exceptions

Every failure is told to the caller by an exception of a named class, and the class says
whether the handling may have taken place. They all derive from Koloq's `ActorException`:
a `catch (e : ActorException)` written for a program without KAM catches them. Those of
`kam` derive from `root.RemoteActorException` (all but `kam.UnreachableException` and
`kam.ReplyTooLargeException`, below), whose `target` is the URL of what failed, and `detail`
what the mesh adds.

### The exceptions of the bus

The verbs of the bus raise them at once: nothing was sent.

| exception | when |
|---|---|
| `kam.BusUnavailableException` | the bus cannot be joined: the program is not a node, the agent cannot be started, a manifest is refused, the scope is the cluster's |
| `kam.UnknownNameException` | no package of the bus declares the name |
| `kam.UnknownIdentityException` | the name is declared, and nobody holds this identity: a single name nobody publishes, a key of a group nobody connected |
| `kam.WrongKindException` | the verb does not apply to the kind of the name; `kind` and `verb` say which applies (chapter 3) |
| `kam.NoNodeException` | no node can carry the actor: at tier 0, a name on demand or an actor pool (chapter 3) |
| `kam.NameMismatchException` | `connect` under a name that is not the one the manifest declares for the class, or for a class no manifest declares |
| `kam.IdentityTakenException` | `connect` to an identity another actor holds, in your program or in another one of the session |
| `kam.AlreadyConnectedException` | `connect` of an actor already connected to this bus |
| `kam.ContractNotImplementedException` | the class of the actor does not implement the contract asked |
| `kam.InvalidUrlException` | the URL is ill-formed: a name, a namespace or a key outside the grammar |
| `kam.OtherBusException` | the URL names another bus |
| `kam.RefusedException` | `connect` in another namespace |

### The exceptions of a call

An `await` on an actor of another program may fail where a local call cannot. Whether the
handling may have taken place decides what you can do: send the call again when nothing
was handled; when it may have been, send it again only if the handling is idempotent
(`message_id`).

| exception | what happened | handled? |
|---|---|---|
| the exception the handling raised | the handling failed; `RemoteFailureException` when your program does not know its class | yes |
| `ActorTimeoutException` | no answer within the delay (`within`) | maybe |
| `kam.ServiceDegradedException` | the call is not served; its `reason` says why, its `retry_after_ms` when to try again | no |
| `ActorStoppedException` | the actor stopped or failed | maybe |
| `root.UnknownMessageException` | the actor does not have this method: in this version the contract of an actor of another program is checked here, at the first call | no |
| `root.ActorUnreachableException` | the program of the actor ended, or its link fell | maybe |
| `kam.UnreachableException` | the same, as tier 0 tells it, with `handled` (`NO`, `MAYBE`, `YES`): it derives from `root.ActorUnreachableException` | as `handled` says |
| `kam.ReplyTooLargeException` | the reply is over the bound of a message, which `size` and `limit` give in bytes: it derives from `root.MessageTooLargeException` | yes |

In this version a call to a program that ended raises `root.ActorUnreachableException`
itself, not yet `kam.UnreachableException`: catch the first, and your code catches both.

## `DegradedReason` and the refusal for overload

`ServiceDegradedException` says the call was **not handled**, and why, by its `reason`, a
`kam.DegradedReason`. At tier 0 there is one reason you meet: **`OVERLOADED`**, which an
actor raises itself. An actor that cannot take a message now calls `kam.overloaded(ms)`,
in its handling or in its `onBeforeMessage`, before it has done anything: the caller gets
`ServiceDegradedException`, reason `OVERLOADED`, with the delay to wait before trying again
(one second when the actor gives 0). Since nothing was done, sending the call again after
the delay is always safe.

A refusal nobody waits for -- of a message sent without `await` -- is, in this version, a
failure of the actor, which its supervision judges.

The other reasons are those of a cluster, from tier 1: the call met a node that drains, a
recovery, an open breaker, a full queue:

| reason | why the call is not served |
|---|---|
| `ACTIVATION_WAIT` | too many activations wait on the node |
| `NODE_QUEUE_FULL` | the queue of the node is full |
| `RECOVERY` | a recovery is under way |
| `SURVIVAL_MODE`, `PANIC_MODE` | the cluster is in survival mode, in panic mode |
| `STORAGE_UNAVAILABLE` | the storage does not answer |
| `STOPPED_AFTER_FAILURES` | the actor was stopped after repeated failures |
| `METHOD_BREAKER`, `PROVIDER_BREAKER` | a breaker is open: the method's or the caller's, a provider's |
| `UPGRADE_FAILED` | the upgrade of the actor failed: it is set aside |
| `DATASET_WITHDRAWN`, `PATH_WITHDRAWN` | the dataset, the path was withdrawn |
| `CALLS_MEMORY_FULL` | the memory of the calls the receiver handled is full |
| `DRAINING` | the node of the actor drains and takes no new call |
| `OVERLOADED` | the name or the actor refuses for overload, before any effect |
| `UNPREPARED` | the instance key was not prepared, and its preparation refuses |

Write your code for all of them at once: catch `ServiceDegradedException`, wait
`retry_after_ms`, try again; look at `reason` to log it, not to decide.
