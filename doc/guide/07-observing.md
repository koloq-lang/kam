# 7. Measures, health and the journal

KAM does not invent formats of its own to tell how your actors do: its measures are those of
Koloq's module `metrics`, its health that of `metrics.health`, and what your actors write
goes through Koloq's module `log`. This chapter says what tier 0 gives, and then what this
version of KAM gives today.

## The measures

*Not served by this version yet: see the end of the chapter.*

At tier 0, the runtime measures every actor on the bus, **without a line of your code**:

| measure | kind | labels |
|---|---|---|
| `kam_messages_total` | counter | `name`, `interface`, `message`, `outcome` (`ok`, `exception`, `refused`, `degraded`, `timeout`) |
| `kam_message_duration_seconds` | histogram | `name`, `interface`, `message` |
| `kam_rejections_total` | counter | `name`, `reason` (such as `OVERLOADED`) |
| `kam_calls_total`, `kam_call_duration_seconds` | counter, histogram | `target`, `outcome`: the calls, seen from the caller |
| `kam_call_retries_total` | counter | `target`, `reason` |
| `kam_actors_active`, `kam_restarts_total`, `kam_watchdog_stops_total` | gauge, counters | `name` |
| `kam_actor_pool`, `kam_actor_pool_queue` | gauges | `name` (and `state`, `busy` or `idle`): the copies of an actor pool, and the calls waiting for one |
| `kam_node_ready`, `kam_node_draining` | gauges, 0 or 1 | – |
| `koloq_vm_*` | | the virtual machine, as `metrics.register_vm()` gives it |

- **The format is Prometheus text** (0.0.4), that of `metrics.text()`: names in lowercase
  and `_`, the unit in the name (`_seconds`, `_bytes`), `_total` for a counter; the
  durations of the runtime are in seconds.
- **The labels** are `namespace`, `package`, `version`, `node`, and, by the measure, the
  published `name`, the `interface`, the `message`, the `target` called, the `reason` (the
  name of a `DegradedReason`), the `exception` (its class). **Never the key of an actor,
  nor a caller**: a measure has a bounded number of series.
- **The prefix `kam_` is the runtime's.** Your program may use `metrics` directly, for
  measures of its own: the runtime of its node reads `metrics.text()` and exports it with
  the labels above added; a name of yours that starts with `kam_` is dropped, and counted.
- **A measure never blocks a message**: the values live in the virtual machine, outside the
  heaps of the actors.

## Health: `/livez` and `/readyz`

*Not served by this version yet.*

The health of a program is that of `metrics.health`: it is **alive** until it says
`set_live(false)`, and **ready** when `metrics.health.is_ready()` is true, every component it
declared being ready.

At tier 0, **the agent of the session serves the collection point** on the local interface,
at the address `[telemetry] listen` of its file:

| path | what it answers |
|---|---|
| `GET /metrics` | the measures above, of the programs of the session |
| `GET /livez` | `200` while alive; `503` and the reason after |
| `GET /readyz` | `200` when ready; `503` and what is not ready; the health of each node is `kam_node_ready` |

as `metrics.health.mount` serves them for a program alone.

## The journal

*No journal service in this version yet: what your actors write goes where Koloq's `log`
sends it (see the end of the chapter).*

The journal keeps what happened, in three families: what the runtime sees (a program that
joins or leaves, an actor restarted), what your actors write, and the audit (who did what,
allowed or refused). At tier 0:

- **Writing is always allowed**, and is a plain send: the actor does not wait for it, and it
  does not count in the duration of its message.
- **Your actors write with Koloq's `log`.** By default, what they write is kept from the
  level `warn` up; handling a message writes no line, it only moves the counters above. A
  finer level is turned on for a time, then goes back by itself.
- **The runtime adds what the actor does not write**: the time, the node, the namespace,
  the package and its version, the URL of the actor, the caller of the message, the trace
  identifier and the call identifier. An actor cannot pass for another in the journal, and
  an entry is tied to its call by the call identifier.
- **A secret or a token is never written** by the runtime, the agent nor the services. What
  your actor writes itself is not checked: do not write a secret.

An actor that writes what went wrong, with the call it belongs to. Koloq's `log` gives the
fields:

```koloq
module till

import log
import kam

actor interface TillApi {
    fn pay(cents : int64) -> bool
}

/# A till: it refuses a payment that is not one, and says so in the journal. #/
actor class Till extends kam.BusActor implements TillApi {
    fn pay(cents : int64) -> bool {
        if cents <= 0 {
            val entry : log.Logger = log.root().with_field("call", self.message_id())
            entry.warn("refused a payment of {cents} cents")
            return false
        }
        return true
    }
}
```

## What this version gives today

This version of KAM is tier 0 under way, and **none of the above is served yet**:

- the runtime publishes no `kam_*` measure, and the agent of the session serves no
  `/metrics`, `/livez` nor `/readyz`: its file refuses a table `[telemetry]`, by its name;
- the build of Koloq this version is checked with has no module `metrics` yet: a program of
  yours cannot publish measures of its own through it with that build;
- there is no journal service: what your actors write with `log` goes where Koloq's `log`
  sends it, a line on the standard error for `WARN` and above
  (`<milliseconds> WARN call=... refused a payment of 0 cents`), without what the runtime
  will add. Write it already as the example does, with the call identifier as a field: the
  line ties to its call today, and the journal will keep it.

What you can observe today:

- `kam-bench local` and its report: the durations of each scenario, its checks, and the
  measures of the pass, in `report.json` (chapter 6);
- the agent itself, started by hand to watch its output (chapter 5), and the directory of
  the session, whose sockets say which programs are in it.
