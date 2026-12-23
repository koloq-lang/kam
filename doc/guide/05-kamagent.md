# 5. The agent, `kamagent`

The bus of your session has one agent, the program `kamagent` in its mode **session**. It
holds the directory of the bus `local`, the names the programs of the session publish, and
nothing else: no message between two programs passes through it, and it keeps nothing on
the disk. You do not install it nor start it: the programs do.

## Its life

- **The first program that opens the bus starts it.** `kam.open()` looks for the socket of
  the agent in the directory of the session; when there is none, it starts the agent,
  detached, under your account, and waits until it listens. Two programs that start
  together start one agent: the first takes a lock, the second waits for the socket.
- **It is a node too**, the node `kamagent`: `kqvm --host --node kamagent kamagent.kqx
  --session`.
- **The program it starts** is the one `KAM_AGENT` names, a `.kqx` (run as the node
  `kamagent`) or a command; else the `kamagent.kqx` beside the program; else the command
  `kamagent` on the `PATH`. The programs of the KAM workspace find it beside them in
  `target/debug`.
- **Each program makes itself known to it**, then publishes its names through it, and
  looks up the names of the others through it. When a program ends, the agent sees its
  connection close and withdraws what it published.
- **It stops when no program has used it for its delay**, 60 seconds unless its file or
  its option says otherwise: a series of short commands does not start it again each time.
- **A stopped agent does not stop the calls between programs.** The programs go on talking
  through the references they hold; what goes through the agent stops: looking up,
  publishing. The next program that needs the agent starts it again, and every program of
  the session, seeing it back, makes itself known again and publishes its names again.

What the agent does not do: it never starts a program because a name is called. A name
nobody publishes is an unknown identity; starting a service when its name is called stays
the work of the supervisor of your system (systemd, launchd).

## The directory of the session

The sockets and the locks of the session live in one directory:

1. `KAM_SESSION_DIR`, when it is set;
2. else `$XDG_RUNTIME_DIR/koloq`, the runtime directory the system gives your session;
3. else `run` under your Koloq directory, `$KOLOQ_HOME` (by default `~/.koloq`).

It is **yours alone** (`0700`): it is made so when missing, and the agent and the programs
refuse one open to other accounts. A peer that connects to a socket of the session is named
by the system (`SO_PEERCRED` on Linux, `getpeereid` on macOS), and refused when it is
another user.

What you find in it while the session runs:

| file | what it is |
|---|---|
| `kam-agent.sock` | the socket of the agent |
| `kam-agent.pid` | the process number of the agent, then its incarnation, one a line |
| `kam-agent.run`, `kam-agent.start`, `kam-agent.sock.lock` | the locks: the running agent's, the one of who starts it, the socket's |
| `kam-<number>.sock` | the socket of a program of the session, on which the others call its actors |

Two sessions apart, on one account, are two directories: this is how the tests of
`kam.testing` run a session of their own (chapter 6).

## Its file

The agent reads a file of its own: `KAM_AGENT_FILE`, else `kam/agent.toml` under your Koloq
directory (`~/.koloq/kam/agent.toml`), or the file `--file` names. Without a file it takes
its defaults. This version reads:

```toml
[agent]
mode = "session"     # the only mode of tier 0; "machine" and "pod" come with the cluster

[session]
idle = "5min"        # the delay after which an agent nobody uses stops; 60s by default
```

The file is read **strictly**. A table, a key or a value the agent does not know is
refused, with its line, and the agent does not start; the keys planned for later versions
-- `roles`, `socket`, `max_passes`, `expose` of `[session]`, the modes `machine` and `pod`
-- are refused by their name, never ignored. Had the file above `idel` for `idle`:

```text
kamagent: the file '/home/ada/.koloq/kam/agent.toml' is refused: line 5: [session] has no key 'idel'
```

## Its command

You start the agent yourself only to watch it: started by a program, its output is
discarded.

```sh
kqvm --host --node kamagent target/debug/kamagent.kqx --session                 # the session of your account
kqvm --host --node kamagent target/debug/kamagent.kqx --session --idle 10s      # stops 10 s after its last program
kqvm --host --node kamagent target/debug/kamagent.kqx --session --dir /tmp/s1   # a session of its own directory
kqvm target/debug/kamagent.kqx --version                                        # kamagent 0.1.0
```

| option | what it does |
|---|---|
| `--session` | the mode session; required in this version |
| `--dir DIR` | the directory of the session, instead of `KAM_SESSION_DIR` and the defaults |
| `--file FILE` | its file, instead of `KAM_AGENT_FILE` and the default; it must exist |
| `--idle DELAY` | the delay of its stop, a duration (`60s`, `5min`): it wins over the file |
| `--version` | prints its version |

It exits 0 when it stops, 0 too when an agent already serves the session (it leaves that one
alone), 1 when its file is refused or the directory cannot be used, 2 for a wrong command.

## The environment

| variable | read by | what it says |
|---|---|---|
| `KAM_SESSION_DIR` | the programs, the agent | the directory of the session |
| `KAM_AGENT` | the programs | the agent to start: a `.kqx` or a command |
| `KAM_AGENT_FILE` | the agent | its file |
| `XDG_RUNTIME_DIR` | the programs, the agent | the runtime directory of the session, when the system gives one |
| `KOLOQ_HOME` | the programs, the agent | your Koloq directory, `~/.koloq` by default |
