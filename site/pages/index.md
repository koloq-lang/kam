<!-- description: The Koloq Actor Mesh (KAM): the actors of several Koloq programs find and call one another as the actors of one program do. Tier 0: the programs of one machine. -->
<!-- class: wrap -->

<div class="hero">
<div>

# Actors that reach <span class="grad">across programs</span>

<p class="lead">The Koloq Actor Mesh (KAM) lets the actors of several Koloq programs find, call and supervise one another as the actors of one program do: an actor calls an actor of another program with <code>await</code>, through the contract it implements.</p>

<p class="note badge">KAM @@VERSION@@: tier 0, the programs of one machine</p>

<div class="buttons"><a class="button main" href="guide/index.html">Read the guide</a><a class="button" href="install.html">Install</a><a class="button" href="@@REPOSITORY@@">GitHub</a></div>

</div>
<p class="mesh-logo"><img class="on-light" src="assets/brand/koloq_mesh_logo_light.svg" width="481" height="193" alt="Koloq Actor Mesh" /><img class="on-dark" src="assets/brand/koloq_mesh_logo_dark.svg" width="481" height="193" alt="Koloq Actor Mesh" /></p>
</div>

<section>

## The bus

A program opens a **bus**, puts some of its actors on it under names, and reaches the
actors other programs put there. The calls go from one program to the other directly; the
agent of the bus, `kamagent`, only keeps the directory of the names.

<div class="cards">
<div class="card">

#### Publish an actor

<p>An actor class that extends <code>kam.BusActor</code> and implements an <code>actor interface</code> is published under a name. Nothing else in its code changes: it may still hold files, sockets and native resources.</p>

</div>
<div class="card">

#### Call it from another program

<p>Another program looks the name up, gets a reference typed by the contract, and calls it with <code>await</code>, as it calls its own actors. A failure of the other program is an exception it can catch.</p>

</div>
<div class="card">

#### Nothing to install but Koloq

<p>The bus of a user's session needs no cluster and no service: the first program that opens it starts the agent, which stops once nobody uses it.</p>

</div>
<div class="card">

#### Tested like one program

<p>The bus of a process, <code>kam.open(kam.Scope.PROCESS)</code>, holds the actors of several parts of a program in one process: its tests run on it, with nothing started beside them.</p>

</div>
</div>

</section>

<section>

## Delivered in tiers

Each tier is usable on its own and contains the ones before it. **Tier 0 is the one
available**; the others are planned.

<dl class="uses">
<div><dt>0. One machine</dt><dd>The programs of one user talk on the bus of their session, without a cluster.</dd></div>
<div><dt>1. Many machines</dt><dd>The distributed application: the cluster, fixed placement, the directory, security.</dd></div>
<div><dt>2. Resident actors</dt><dd>Actors that KAM may put to sleep, move to another machine and bring back after a crash.</dd></div>
<div><dt>3. Live migration</dt><dd>Resident actors captured while they wait on a call, and moved live.</dd></div>
</dl>

</section>

<section class="end">

## Start

<p class="intro">Install Koloq and KAM, then follow the guide from your first actor on the bus to the tests of your programs.</p>

<div class="buttons"><a class="button main" href="install.html">Install</a><a class="button" href="guide/index.html">Guide</a><a class="button" href="examples/index.html">Examples</a><a class="button" href="api/kam/index.html">API reference</a></div>

</section>
