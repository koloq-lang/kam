# 6. Testing

KAM gives you two places to test on, and a bench:

- **the bus of a process**, for the tests of your actors: no agent, no other program, as
  fast as any unit test;
- **a session of `kam.testing`**, for the tests of your programs together: real programs,
  each a node, and the agent they start, in a session the test makes and removes;
- **`kam-bench local`**, which plays the scenarios of tier 0 on your machine.

## On the bus of a process

`kam.open(kam.Scope.PROCESS)` gives the bus of the test program alone. Your actors are
connected and called on it as on any bus, and `koloq test` puts the manifests your packages
deploy on the path of the resources (`target/debug/resources`), so the names are those of
your manifests: a test program on this bus needs nothing more.

Tests import the library of a package (Koloq's rule): put your actors in `src/lib.kq`, and
the program, when there is one, in `src/main.kq`, as the example `bakery` does
(`targets = ["kqs", "kqx"]`). A test of the actors of the example `kitchen` (the example has
no tests of its own: this one would be its `tests/kitchen.kq`):

```koloq
program kitchen_test

import test
import kam
import kitchen

/# The bus of this test program alone: no agent, no other program. #/
fn a_bus() -> kam.Bus {
    return kam.open(kam.Scope.PROCESS)
}

fn test_the_oven_bakes_for_its_caller() {
    val bus : kam.Bus = a_bus()
    _ = bus.connect<kitchen.OvenApi>(spawn<kitchen.Oven>(), "kam:kitchen.oven")
    val oven : kitchen.OvenApi = bus.lookup<kitchen.OvenApi>("kam:kitchen.oven")
    val baked : string = await oven.bake("bread")
    test.assert_eq<string>(baked, "bread baked for {bus.caller().principal}")
    val count : int32 = await oven.baked()
    test.assert_eq<int32>(count, 1)
    bus.disconnect("kam:kitchen.oven")
}

fn test_the_bakers_are_a_pool() {
    val bus : kam.Bus = a_bus()
    test.assert_eq<string>(bus.describe("kam:kitchen.baker").kind, "actor-pool")
    test.assert_throws<kam.NoNodeException>(|| { _ = bus.get<kitchen.BakerApi>("kam:kitchen.baker") })
    test.assert_throws<kam.WrongKindException>(|| { _ = bus.connect<kitchen.BakerApi>(spawn<kitchen.Baker>(), "kam:kitchen.baker") })
}

fn main() -> int32 {
    var runner : test.TestRunner = test.TestRunner()
    runner.add("the oven bakes for its caller", test_the_oven_bakes_for_its_caller)
    runner.add("the bakers are a pool", test_the_bakers_are_a_pool)
    return runner.run_and_report()
}
```

`koloq test -p kitchen` runs it; run as a program, it ends with:

<!-- guide: output lines -->
```text
[PASS] the bakers are a pool (0 ms)
2 cases: 2 PASS, 0 FAIL, 0 ERROR, 0 SKIP
```

## Programs together: `kam.testing`

`import kam.testing` is the bench of tier 0. A test makes a **session**, `kam.testing.session()`:
a directory of its own, yours alone, with a file of the agent whose delays the test gives.
It starts programs in it, each a node of its own, stops them, freezes them, kills the agent,
and joins the bus of the session itself.

The tests of the example `bakery`, `examples/bakery/tests/bakery.kq`, run the real
`bakery.kqx`; `koloq test -p bakery` runs them. Three helpers of that file are not shown
here: `bakery_kqx()` and `here_agent()` give the paths of `bakery.kqx` and `kamagent.kqx`
the build made, and `reaching(bus, verb, url)` tries the verb on the URL and gives what
happened as a text: `"found"`, or the exception it raised (`"UnknownIdentity"`, ...). The
tests share one session, made at the first test:

<!-- guide: excerpt examples/bakery/tests/bakery.kq -->
```koloq
fn quick() -> struct kam.testing.Durations {
    var d : struct kam.testing.Durations = { wait_ms: 20000, idle_ms: 5000 }
    return d
}
// ...
/#
The session of the tests. A program joins the bus of one session, the first it opens: the
tests share this one, and run in the order they are added.
#/
var shared : kam.testing.TestSession

fn a_session() -> kam.testing.TestSession {
    if shared == nil {
        shared = kam.testing.session(1, quick())
        shared.use_agent(here_agent())
        shared.use_program(bakery_kqx())
    }
    return shared
}
```

A test starts the program that serves, **waits until its name is published**, and kills it
**whatever happens**, in a `finally`: a test that fails early leaves no program running, and
the next test can start it again. The helper takes the part of the test as a function:

<!-- guide: excerpt examples/bakery/tests/bakery.kq -->
```koloq
fn with_the_oven(part : fn(kam.testing.TestSession, kam.Bus)) {
    var s : kam.testing.TestSession = a_session()
    _ = s.start("oven", ["serve"])
    val bus : kam.Bus = s.bus()
    try {
        s.wait_until("the oven is published", || -> bool { return reaching(bus, "lookup", "kam:kitchen.oven") == "found" })
        part(s, bus)
    } finally {
        s.kill("oven")
    }
    s.wait_until("the oven is withdrawn", || -> bool { return reaching(bus, "lookup", "kam:kitchen.oven") == "UnknownIdentity" })
}
```

The part runs the program that calls to its end, and calls the oven itself, as a third
program:

<!-- guide: excerpt examples/bakery/tests/bakery.kq -->
```koloq
fn call_from_one_program_to_the_other(s : kam.testing.TestSession, bus : kam.Bus) {
    // The program that calls is the application's own, run to its end.
    val user : string = bus.caller().principal
    val out : process.Output = s.run("client", ["order", "bread"])
    test.assert_eq<int32>(out.code, 0)
    test.assert_eq<string>(process.stdout_string(out), "bread baked for {user}\n")
    // And the test itself, a third program, calls the oven too.
    val oven : kitchen.OvenApi = bus.lookup<kitchen.OvenApi>("kam:kitchen.oven")
    val said : string = await oven.bake("rolls")
    test.assert_eq<string>(said, "rolls baked for {user}")
    val n : int32 = await oven.baked()
    test.assert_eq<int32>(n, 2)
}

fn test_a_call_from_one_program_to_the_other() {
    with_the_oven(call_from_one_program_to_the_other)
}
```

Unlike a test on the bus of a process, this test program joins the bus of a session, so it
must run as a node, and `koloq test` runs it so only when told. That is what a **case** of
`tests/cases.toml` is for, a file of Koloq's test tool: `vm_args` are the options of the
virtual machine, and `env` sets the path of the resources to those of the run (`{bin}` is
the directory of the built programs), where the manifests of the application are:

<!-- guide: excerpt examples/bakery/tests/cases.toml -->
```toml
[[case]]
id = "bakery"
program = "bakery"
vm_args = ["--host", "--node", "driver"]
timeout = 180
env = { KOLOQ_RESOURCE_PATH = "{bin}/resources" }
```

And its `main` stops the session at the end, which ends what it started:

<!-- guide: excerpt examples/bakery/tests/bakery.kq -->
```koloq
    val code : int32 = runner.run_and_report()
    a_session().stop()
    return code
```

### What a session gives

| call | what it does |
|---|---|
| `kam.testing.session()` | a session under the seed and the delays of the run; `session(seed, delays)` under yours |
| `use_program(kqx)`, `use_agent(kqx)` | the program `start` and `run` play by default, and the agent the programs start |
| `start(node, args)` | starts the program as the node `node`; it runs until it ends or the session stops it |
| `run(node, args)` | runs it to its end and gives its exit status and output; past the bound of a wait, it is killed |
| `kill(node)`, `pause(node)`, `resume(node)` | kills it (`SIGKILL`), freezes it (`SIGSTOP`), lets it go on |
| `kill_agent()`, `pause_agent()`, `resume_agent()` | the same for the agent; `agent_pid()`, `agent_listens()` look at it |
| `bus()` | the bus of the session, joined by the test program |
| `wait_until(what, check)` | waits until `check` holds, within the bound of the session's waits |
| `draw(bound)`, `pick(items)`, `seed()` | a number, an element, drawn from the seed of the session |
| `dir()`, `agent_file()` | the directory of the session, and the file of its agent |
| `stop()` | kills what the session started that still runs (a node started again included), then the agent, and removes the directory |

A program the session starts may say it is ready by `kam.testing.mark_ready()`; the test
waits for it with `wait_ready(node)`.

### Three habits

- **Wait for a state, never for a delay.** There is no `sleep` in a test of the bench:
  `wait_until("the oven is withdrawn", check)` looks at the check every 20 ms, and fails
  past its bound with a `kam.testing.WaitException` that says what it waited for.
- **Draw by the seed.** What a test draws by chance it draws from the session
  (`draw`, `pick`), never from a clock: print `seed()` when a test fails, and the run is
  played again under the same draws with `KAM_TEST_SEED` set to it.
- **The delays are parameters**: the bound of a wait (20 s by default) and the idle delay of
  the agent (5 s). `kam.testing.session()` takes them from the environment of the run,
  `KAM_TEST_WAIT` and `KAM_TEST_IDLE` (durations, such as `30s`), and its seed from
  `KAM_TEST_SEED`: a slow machine gets longer bounds without a change to the test.
  `session(seed, delays)`, as `bakery`'s tests use it, takes yours and reads none of them.

A program joins the bus of one session, the first it opens: the tests of one test program
share one session, as `bakery`'s do.

## The bench: `kam-bench local`

`kam-bench local` plays the scenarios of tier 0 on your machine, each a node of its own, with
the agent of their session:

```sh
koloq build
kqvm target/debug/kam-bench.kqx local                     # every scenario, under a seed it draws
kqvm target/debug/kam-bench.kqx local --seed 42 S07       # one scenario, under a given seed
```

| scenario | what it checks |
|---|---|
| S01 | the bus of the session: the agent started by the first program, killed, started again, the programs publishing their names again |
| S02 | a peer of another account is refused: the session is the user's alone; `caller()` names the user |
| S07 | the directory: an identity taken, an unknown name told from an unknown key, a publication seen at once, a withdrawal seen within a bound |

| option | what it sets |
|---|---|
| `--seed N` | the seed of the pass; by default one is drawn |
| `--wait DUR` | the bound of a wait (20 s) |
| `--idle DUR` | the idle delay of the agent (5 s) |
| `--limit DUR` | the bound of a scenario (3 min): past it, the scenario is killed |
| `--report DIR` | where the report goes |

**The report** of a pass is a directory named by its date and seed, under `--report`, else
`KAM_BENCH_REPORTS`, else `kam/bench` under your Koloq directory: `report.txt`,
`report.json` (the scenario, the level, the machine, the seed, the delays, the durations,
the result, the measures) and the output of each scenario. A pass that fails prints the
command that plays it again, under the same seed. It exits 0 when every scenario passed, 1
when one failed, 2 for a wrong command.

The level of this bench is **N0**: one machine, one account. The refusal of a program of
another account needs a second account: S02 runs its other checks, reports that one
`skipped` (and the scenario `passed` when nothing failed); it is played by hand.
