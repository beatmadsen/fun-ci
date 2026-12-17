# fun-ci architecture and decisions

How fun-ci is built and why: the split between the gem and the renderer, how
the renderer draws, how it is distributed, how pipelines are isolated, the
quality standards, and how agents are to polish the console. Each decision says
what would make us revisit it. What fun-ci is for, and what the developer
sees, is in [`design.md`](design.md).

## Engineering goals

These serve the product goals in `design.md` (all is well at a glance, and
fun).

1. Ruby orchestrates, Rust renders the console. **Only rendering is in Rust.**
2. intent-record's test and code-quality standards apply to the whole repo.
3. Agents build fun-ci from acceptance tests, and evaluate and iterate on the
   console and its animations.
4. Each pipeline runs in a worktree of its own, checked out at its commit.

## The boundary

| Stays in Ruby | Moves to Rust (`fun-ci-renderer`) |
|---|---|
| `BoardData` (SQLite reads, paging) | Terminal ownership: raw mode, alt screen, resize, key reading |
| `KeyHandler` state: cursor, confirm, cancel | Layout, colour, truncation, header/footer/empty state |
| `StreakCounter`, `StageChangeDetector`, a run's milestones (they decide *events*) | Formatting of durations, relative times, hashes |
| Cancelling runs, the refresh/poll policy | Spinner, every animation, frame timing |
| Spawning and supervising the renderer | The header's scenes, which one plays, their queue, and how they are painted |

Rule of thumb: Ruby decides **what is true**; Rust decides **how it looks**.
Ruby never emits an ANSI escape.

**Decision — one tick, one frame.** Scenarios draw on `tick` only; `board`
just replaces state. The header's scenes play on a clock that only moves
forward, which in a scenario is the sum of its ticks, so a scenario still
maps one tick to one frame and the time of each frame is known.
*Revisit if* a scenario needs frames drawn between ticks.

**Decision — formatting lives in Rust.** Ruby sends raw values (epoch seconds,
milliseconds, full SHAs). "2m" must keep ticking between Ruby pushes, and
the renderer owns the clock, so it owns the formatting.
*Revisit if* formatting rules start needing data only Ruby has.

**Decision: Ruby orders the rows.** The table shows a branch's newest run,
grouped by project with what needs you first (design.md, The console). Which
row comes next is also where `j` moves the cursor and what `c` cancels, and
the cursor lives in Ruby, so Ruby sends one run per branch in the order they
are shown, and the renderer draws them as they come, only choosing how much
air and how many passed rows fit.
*Revisit if* the renderer comes to own the cursor.

## Process model and protocol

`fun-ci console` (Ruby) spawns `fun-ci-renderer` as a child process.

- **stdin of the renderer:** JSON Lines from Ruby.
- **stdout of the renderer:** JSON Lines to Ruby.
- **The terminal:** the renderer opens `/dev/tty` itself. The pipes never carry
  terminal bytes, and a Ruby crash can't leave the terminal in raw mode because
  the renderer restores it on EOF.

Full message spec: [`renderer-protocol.md`](renderer-protocol.md).

**Decision — subprocess, not a native extension (magnus/rb-sys).** Crash
isolation, a renderer that runs and is tested headless on its own, and no C
toolchain at install time. *Revisit if* the per-frame JSON cost ever shows up
in a profile (it won't at 10 fps and ≤200 rows).

## Drawing the console

Each frame is composed in one ratatui buffer (`renderer/src/board_view/`): the
header's scene across the top 14 rows, the table and its footer below it, then
the effects over both. A ratatui `Terminal` compares the buffer with the last
frame's and hands the cells that changed to `AnsiBackend`
(`renderer/src/output/backend.rs`), which writes them as bytes: a cursor move
where a cell does not follow the one before, a style escape only where the
style changes, and colours in 24-bit or the nearest of xterm's 256. The live
session sends those bytes to the terminal and the headless replay keeps them,
so both draw the same bytes for the same state and clock. The table draws in
ratatui's own terms: the sky under the header is a widget filling each row
with its shade (`renderer/src/table/sky.rs`), each line is a `Line` of styled
spans placed at its columns, and the lead's block is a `Block` with a border
set of half blocks and quadrant corners, drawn behind the lead's lines
(`renderer/src/table/sheet.rs`).

**Decision: ratatui, drawing through a byte backend of our own.** ratatui
brings the buffer, the diff between frames and text measured by the columns it
fills, all of which the renderer used to do by hand: a line printer, a second
diff for the header alone, and names measured in characters, which put a
Chinese or Japanese branch name out of line with the rows around it. Its
crossterm backend writes to the terminal itself, and the renderer needs the
bytes, for the headless replay and its tests, in a colour depth it chooses. So
ratatui is built without its default features and draws into `AnsiBackend`.
A clear, a change of colour depth and a resize in one frame clear the screen
once, and a new depth clears it, since ratatui would redraw only the cells
that changed and leave the rest in the old colours.
*Revisit if* the renderer stops needing its frames as bytes.

**Decision: the table and the animations never see each other.** The table
(`renderer/src/table/`) draws its lines and says where it put each run's row,
the columns a row spans and the first of its marks; `board_view` hands that to
the animator as `Places`, and the effects land there. The animator (`animator/`, `animation/`,
`art/`, `scenes/`) knows where a mark is, never how the table drew it: an
effect changes the colour of the cell the table drew, and leaves its glyph and
the paper behind it alone. What both need, the model, the portable maths and
the output, has a module of its own. `tests/suite/decoupling.rs` fails on an
import either way.
*Revisit if* an effect needs more of the table than where a row and its marks are.

**Decision: stage effects are tachyonfx fades, timed by the clock.** An effect
on a stage's mark lights it in a colour of its own and fades, over a few
tenths of a second, back to however the row draws it: gold for a pass, amber
twice for a timeout, white on red cooling for a failure. tachyonfx plays each
on the one cell of its mark, which follows the board as rows move, and one at
a time on a mark. Effects and banners are timed by the animation clock, so a
key press or a board arriving between ticks does not speed them up. Each step
of an effect starts at the exact time it is due; a tachyonfx sequence would
start its next step a frame late whenever the last one ended on a frame.
tachyonfx is built without `std`, which would ease some curves with the
platform's `powf` and break the snapshots across platforms;
`tests/suite/portable_maths.rs` checks the build.
*Revisit if* an effect needs tachyonfx's own sequencing.

**Decision: row effects are tachyonfx too, and leave the marks alone.** A
run's end washes its row: `fx::fade_from` in the colour of how it ended, with
a left-to-right `SweepPattern`, so the colour drains across the row. A running
row carries a band of light, an `fx::effect_fn` repeated for as long as the
run runs and cancelled when it stops. Both play on a `RefRect` that follows
the row, and both skip the marks through a `CellFilter` on a second
`RefRect`, since the marks' own effects say which stage it was. The band
lifts colours in four steps and the headings' rules fade in six, so a frame
changes few cells and a 256-colour terminal shows no banding; the band's
maths is additions and rounding only, the same on every machine.
*Revisit if* a row effect needs to change a mark.

## Animations as scenes

In 1.x each animation was a Ruby module of ANSI strings, and 2.0 first carried
them over as JSON frames of text. The header's animations are now scenes:
Rust code in `renderer/src/scenes/` that paints a picture of light on a pixel
canvas for any moment and any width (`renderer/src/art/`: glows, streaks,
noise, sprites, a tone curve), which is then encoded as terminal cells. Each
cell covers 4x8 pixels and is drawn as whichever quadrant or lower-block glyph,
or up to three braille dots, in two colours, comes closest to them, in 24-bit
colour where the terminal has it.

**Decision: scenes in code, not frames as data.** Frames of text limit an
animation to one glyph and colour per cell and one width. Painting in pixels
gives gradients, soft light, anti-aliased shapes and particles, and a scene
fills the header at any width. The cost is that iterating on a scene means a
rebuild (seconds), not an edit to a data file.
*Revisit if* scenes need editing by people who do not write Rust.

**Decision: the header follows the run's milestones.** The console is
meant to be read from the corner of the eye, so the header plays one scene per
milestone a run reaches (lint passed, build passed, fast passed, passed, or
failed), each milestone drawing from its own pool, and queues them so none cuts
another short. Ruby works out the milestones from the stage rows and sends them
as events; the renderer picks, queues and plays the scenes. A run's status is
derived from its stages in one write, so the order in which the foreground
pipeline and the forked slow suite finish cannot change the verdict.
Requirements in `acceptance-tests.md` §7.
*Revisit if* the queue falls so far behind that a scene is taken for a later
run's.

**Decision: portable maths.** Scene, art and table code calls
`maths::Portable` (the `libm` crate) instead of `f64::sin` and friends, which
call the platform's maths library and differ in the last bit between macOS
and Linux; one such difference tips a cell to another glyph, and a snapshot
recorded on one platform fails on the other. `tests/suite/portable_maths.rs` holds the rule.
*Revisit if* the snapshots stop pinning the header's cells.

## Distribution

**Decision — precompiled platform gems** (the tailwindcss-ruby pattern), built
in GitHub Actions for `x86_64-linux`, `aarch64-linux`, `x86_64-linux-musl`,
`arm64-darwin`, `x86_64-darwin`. The binary sits at
`libexec/fun-ci-renderer` inside the platform gem.

The plain `ruby`-platform gem also exists. Everything except `fun-ci console`
works without the renderer; `console` then prints how to get one
(`cargo install fun-ci-renderer`, or set `FUN_CI_RENDERER`).

Renderer lookup order: `FUN_CI_RENDERER` → bundled `libexec/` → `PATH`.
The renderer reports its protocol version in `ready`; a mismatch is a clear
error, never a garbled screen.

CI installs every built platform gem into an empty `GEM_HOME`, finds the
renderer through the gem's own lookup, and has it draw a frame headless
(`script/smoke-platform-gem.sh`; lesson from agent-tome and agent-chat:
whatever no clean install checks, drifts).

The renderer in the two glibc gems (`x86_64-linux`, `aarch64-linux`) runs on
glibc 2.34 or newer. The linker binds each glibc symbol at the version the
build machine's glibc gives it, so a newer runner image could raise that floor
without anyone choosing to. CI reads the versions the built renderer asks for
(`objdump -T`) and fails above 2.34 (`script/glibc_floor.rb`, after the build
in `gems.yml`). Raising the floor leaves out the distributions below it, so it
is a decision with a changelog entry, never a side effect of a runner image.

## Worktree isolation for pipelines

Problem in 1.x: the pre-commit hook records `git rev-parse HEAD` — the
*parent* commit — and the stages run in `Dir.pwd`, so they test a working tree
that is still being edited, under the wrong SHA. Pre-push's slow suite has the
same problem if you switch branches while it runs.

**Decisions:**

- The non-blocking hook becomes **post-commit** (the SHA exists then).
  `install-hooks` replaces a fun-ci pre-commit hook it owns; `check` warns
  about a legacy one. Pre-push stays.
- `install-hooks` leaves another tool's hook alone, except git-lfs's own
  (recognised by its shape, as its wording changes between versions): fun-ci
  writes a hook that runs fun-ci's and then git-lfs's, keeping a push's ref
  list in a file so both read it. `check` warns of a post-commit or pre-push
  hook that doesn't run fun-ci.
- Each pipeline runs in a **pooled worktree** under
  `<state dir>/projects/<repository>-<digest of its git directory>/worktrees/slot-N`,
  one pool per repository, shared by its git worktrees, and outside `.git/`,
  which tools such as Vite refuse to serve files from. A run takes a
  free slot (lock file), `git checkout --detach <sha>`, `git clean -fd`
  (**not** `-x`: ignored caches like `vendor/bundle`, `node_modules`, `target/`
  survive, which keeps the 30 s build budget realistic), runs the stages there,
  and releases the slot when the **last** stage — normally the background slow
  suite — finishes.
- **A run whose slot git or the disk refuses fails where the slot is
  taken.** A worktree folder git may not write, or a full disk, fails the
  checkout, and the slot made again (below) fails too. The pool lets the slot go, and `Trigger` turns the error into a
  `NoSlot`, which records lint and build failed without running, each with
  git's message as its evidence: a fact named `not run`
  (`Evidence::Document.unrun`), which `status` and `why` print on a line of
  its own and `why --json` keeps among the facts, as it keeps a dead
  stage's `ended`. A job whose checkout fails is recorded the same way. The
  run's status follows from those rows as from any. It clears the trigger's pid and prints one line on stderr. In
  the background that is the stderr the hook's fork inherited, and a closed
  one doesn't stop the recording. The trunk check is recorded first, as the
  rescue sits outside it. *Rejected:* recording the run cancelled, which
  shows a row nothing needs and so hides a stuck slot that fails every later
  run, where a failed one makes `why` explain it and `status` exit as for a
  failed run; a status of its own (a schema change); and leaving the run for
  the dead-trigger check, which showed it waiting until another command
  read it.
- **A worktree just made gives lint and build the slow suite's budget once.**
  It has none of those caches, so its first lint and build measure fun-ci's
  doing, not the project. `Worktrees#check_out` says whether it made the
  worktree, and the pool hands that slot out as a `ColdSlot`; a budget still
  applies, so a hang ends. Each stage row keeps the budget it ran to, and
  `status` reads a budget above the stage's usual one as a cold worktree's,
  since nothing else raises it; were budgets ever set per project, that
  would need a flag of its own. *Rejected:* a warm-up command, a step people
  forget; and no budget at all, which would let a hang hold the push.
- **A slot git can't check out in is made again.** git's removal of a
  worktree stops part way when a folder in it is read-only (Go's module
  cache) or when it is killed, as the daily cleanup is at five minutes; it
  can leave the folder with no `.git`, or with one naming an entry git has
  already dropped, and git then neither checks out there nor adds a worktree
  into a folder that isn't empty. `Worktrees#check_out` reads the slot's
  `.git` (`WorktreeLink`) and, when it names no entry git has, removes what
  is there (`FolderTree`: each folder in it made writable, no link followed)
  and adds the worktree, a cold one. It does the same, once, when git
  refuses the checkout in a slot whose `.git` is sound: a git killed part
  way through (fun-ci's checkout, or one a stage ran there) leaves
  `index.lock` in the slot's entry, and every later checkout there fails on
  it. With the folder gone, `git worktree add --force` drops the old entry,
  the lock with it, and adds the worktree under the same name, so no second
  entry is left. Only when that fails too does the error reach the run. The
  slot's lock, which the caller holds, keeps every other run out meanwhile.
  fun-ci's own removal (`Leftovers::Git`) makes the folders writable and
  removes the worktree's contents before git runs, its `.git` last, so a
  removal cut short leaves a slot still known as fun-ci's by its `.git`,
  which the next cleanup finishes;
  it counts the worktree removed only once the folder is gone. A slot beyond
  the pool left with no `.git` and something in it, by anything else, is no
  entry fun-ci knows as its own, so it stays until removed by hand.
  *Rejected:* removing `index.lock` alone, which mends that one refusal and
  none of the others a killed git can leave, where the remake mends any the
  repository itself doesn't cause.
- **Outputs a project names under `clean:` go when a slot moves off its line
  of history.** A slot's ignored files are only as right as its last run's
  commit: a branch's build left outputs the trunk's next run then tested
  against. When the commit isn't a descendant of the slot's last one,
  `git clean -fdX -- <paths>` removes the ignored files under the named paths
  only, and the slot counts as cold, as a new worktree does. *Rejected:*
  cleaning every run (each build cold, over its budget), `-X` everywhere
  (caches go too), and a slot per branch (more slots, each colder). fun-ci
  can't tell an output from a cache, so the project names them.
- **A slot nobody took for a day is cold too.** Its caches are as warm as a
  run long ago left them: a second slot, taken only when runs overlap, made
  a build rebuild every asset and run over its budget while the first slot's
  took 4 s. Each taker stamps the slot's lock, so the lock's mtime says when
  it was last taken. *Rejected:* sharing ignored files between slots (copying
  `node_modules` and the like, with links that point into one slot).
- **Stopping a stage reaches what left its group.** A cancel and an overrun
  kill each stage's process group, and Node's detached children (Playwright's
  web server) lead a session of their own, so a superseded run left a server
  holding its port. `ps` is read before the kill, since a killed parent's
  children move to init, and each process descended from a stage's group
  that left it is killed too, by its own group when it leads one
  (`ProcessTree`). On macOS a child forked as the KILL arrives misses it,
  so `GroupKill` kills the group again while a member lives, 10 ms apart,
  for at most ten seconds: the forking member dies only once it runs
  again, and on a starved machine ten rounds back to back ended first,
  leaving a job's child holding the job's lock. A cancel kills each
  stage's group again the same way, since the run's own processes are
  dead by then, and so does the end of a project extractor's command
  (`Evidence::CommandRunner`). Linux closes the race in fork (one KILL left no forked
  child in 80 tries), and there a group whose only member is an unreaped
  zombie, as a leader is at an overrun, still answers the probe, so a
  paused wait would last its ten seconds; there the rounds go back to
  back, ten at most. *Rejected:* killing every group in the stage's session (a detached
  child leads a new session), and a grace period after TERM alone (a
  teardown may never come). Not reached: a daemon that forked twice and
  moved to init before the kill.
- `StalePipelineCanceller` also releases the slots of the runs it cancels.
  Slots whose lock names a dead pid are reclaimed.
- A slot's lifetime, the leftovers of slots beyond the pool, and
  `fun-ci prune` are in State and its lifetimes.
- Pool size defaults to 2 and is configurable in `.fun-ci/config`.
- **A slow suite waiting its branch's turn keeps its slot but takes no place
  in the pool.** It runs in its slot's checkout, against what its build
  left there, so it can't let the slot go while it waits; but with two
  slots, one branch's running slow suite and its queued one held both, and
  every other branch's lint and build waited minutes for a slot. A waiting
  suite holds an flock on its slot's mark under `worktrees/waiting/`, and
  the pool tries one more slot for each mark held (`WaitingSlots`), so the
  slots doing work stay at the pool's size until the queued suite's turn
  comes. *Rejected:* letting the slot go and taking any free one at the turn
  (the build's outputs stay behind in the old one), and taking the turn
  before the slot (the turn would wait on lint, build and fast, and order
  the suites by when their phase one ended).

*Revisit if* per-slot caches turn out to go stale in ways `build.sh` can't fix.

## The agent interface

Problem: an agent working in a project got a verdict only on push. The
post-commit run's output went nowhere, a failed stage's output was never kept,
and the console is made for eyes. §9 of `acceptance-tests.md` gives agents
commands that ask about commits (`lib/fun_ci/agent/`).

**Decisions:**

- **The commit is the only event.** Nothing is installed into an agent's
  harness. The post-commit hook prints the `fun-ci wait` command for the
  commit, and `init` writes one instruction into `AGENTS.md` or `CLAUDE.md`:
  run it in the background. A harness that runs background commands and wakes
  the agent when one exits needs nothing more.
- **Runs are keyed on the commit's full SHA**, per project
  (`Persistence::ProjectRuns` scopes every query by `project_path`, since all
  projects share one database); `trigger` resolves whatever revision it is
  given before it records the run. A tree hash was considered and dropped: stage scripts receive the
  commit hash, so a verdict can't safely pass between commits.
- **The database lives in the user's state directory**
  (`$XDG_STATE_HOME/fun-ci`, or `~/.local/state/fun-ci`), not `$TMPDIR`,
  which a sandboxed agent can have its own of.
- **`wait` polls once a second behind a clock seam** (`Agent::Context#clock`),
  so tests script a run's progress per pause and never sleep. It gives a
  commit 5 seconds for the post-commit hook's run to turn up before starting
  one, by spawning `fun-ci trigger --background` rather than forking, so the
  run shares no SQLite connection with the waiting process. It exits 5 when
  the project can't start a run, which the pre-push hook lets through.
- **A waiter protects its run by a heartbeat**, `pipeline_runs.waited_at`,
  set on each poll; the stale canceller skips a run marked in the last 10
  seconds, and never cancels a run of the new run's own commit. A timestamp
  needs no liveness check, so the canceller sends no extra signals. A waiter
  that follows the branch sets none: it asked to move on to a newer commit,
  and agents, told to wait after every commit, follow it, so their runs don't
  keep each other going. A waiter that doesn't follow the branch and finds
  its run cancelled by a newer commit anyway (it lands before the first poll)
  starts the commit again, once, the way it starts a commit with no run.
- **A slow suite that started finishes, and the branch's slow suites take
  turns.** The stale canceller skips a run whose slow stage is `running`. A
  newer run's slow stage is recorded `scheduled` and its forked process blocks
  on an flock per branch (`Pipeline::SlowTurns`, under
  `<state dir>/projects/<repo>-<digest>/slow/`) before it marks the stage
  `running` and starts the script, so the budget counts from its turn. A
  waiting slow suite is still cancellable, and a cancel kills the process
  blocked on the lock, so the next turn goes to the newest commit. An flock
  ends with its holder, so a turn never outlives a dead slow suite, and the
  dead-suite check covers a `scheduled` slow stage as it does a `running` one.
- **A commit's place on its branch is its first run there**
  (`Persistence::Arrival`). A run cancels only runs of commits that arrived
  before its own, and a branch's head, its row on the board and the commit a
  new trunk tip is checked against, is the newest run of the commit that
  arrived last. So a commit run again, by a waiter or by hand, cancels no
  newer commit's run and takes no branch's row from it.
- **Evidence is kept only for failures**: the last 200 lines (64 KB) of a
  failed or over-budget stage's output, and what the extractors picked out,
  pruned to a checkout's 50 newest runs. How much more is kept, and how, is the
  next section.
- **`events` is the difference between two looks at the runs**, so it needs no
  events table: every event follows from the stage rows and their finish order.
  Each event's time (`at`) is the row's own: when the run was recorded, the
  stage ended, the run's status last changed, the check was recorded. A job
  run's `started_at` is replaced by its later start while it waits its turn,
  so the time a commit claimed it is kept apart, in `claimed_at`.

## Evidence of a failed stage

Problem: an agent told a stage failed should never rerun the suite to find out
why, and the cause is often not in the last lines. Gradle and Maven print a
test's stack trace far above their summary, a build can print a hundred errors
after the first one that counts, a Rails test writes to `log/test.log`, a JSON
appender hides the exception among thousands of `debug` lines, and a stage
killed at its budget says nothing about what it was stuck on. §10 of
`acceptance-tests.md` builds `fun-ci why` over evidence picked out at the
moment a stage fails (`lib/fun_ci/evidence/`); what the agent sees is in
`design.md` (Agents).

**Decisions:**

- **Evidence is collected where the stage ran, before its outcome is
  recorded**, since the output, the stage directory, the worktree's files and
  an overrunning process group are all gone within seconds.
  `Pipeline::StageExecution` runs every stage this way, the slow suite in its
  forked child too, and `StageEnd` records the evidence, then how the stage
  exited, then the outcome.
- **Collecting never changes a verdict.** A mistaken entry, an extractor that
  raises or runs out of time, and anything else that goes wrong while
  collecting is kept as a problem, and the outcome is recorded all the same.
  `fun-ci check` reports mistakes in the `evidence` configuration; the trigger
  never reads them.
- **The output is a window on disk**: its first 1 MB and last 7 MB, cut on line
  ends, with a line saying how much was dropped. `OutputWindow` writes it as it
  comes, the tail in two segments that take turns, so neither memory nor disk
  grows with what a stage prints. It lives in a directory per stage
  (`Pipeline::StageDir`, which also holds a project extractor's scratch) in the state
  directory, because it is unmasked until the stage is recorded; the state
  directory is made 0700, and a stage directory whose process died is removed
  when the next stage starts.
- **Everything kept is masked first**: the values of the stage's secret-named
  variables (the environment is given as a hash, never read from `ENV`), the
  shapes of well-known tokens, and a project's own `mask` patterns. Masking is
  a best effort, which is why the state directory is its user's alone.
- **The evidence is one JSON document per stage** (`stage_jobs.evidence`): the
  extractors chosen and why, facts, failures, excerpts and problems, capped at
  256 KB because `why` prints it whole into an agent's context
  (`Evidence::Caps`). Nothing the stage row already holds is repeated in it,
  so nothing stored goes stale; the row gained `exit_status`, `signal` and
  `budget`. The `output_tail` and `failures` columns are still written, for an
  older fun-ci sharing the database.
- **The raw output is a gzip file per stage beside the database**, kept for a
  checkout's 10 newest runs, because SQLite doesn't give a deleted blob's space
  back without a `VACUUM` and one database serves every project. It is there
  for when the extractors chose wrong. `Persistence::Retention` prunes it with
  the evidence (50 runs), and removes any whose stage row is gone.
- **Built-in extractors are Ruby classes; a project's own is a command.** The
  built-ins (`grep`, `section`, `log-file`, `json-log`, `junit-files`,
  `process-tree`, plus `output-tail`, which always runs)
  declare the options they take, which is how `check` validates an entry. A
  project's extractor (`run:`) gets the context as JSON on stdin and prints
  text or JSON, both pinned in `contract/evidence/`. So it can be written in
  the project's own language, is killed with everything it started when the
  budget runs out, and can't crash the trigger or inherit its SQLite
  connection. The cost is a process per extractor, and on macOS the first run
  of a freshly written executable is scanned, which under load has taken past
  the budget (Gotchas in `CLAUDE.md`).
- **Test reports are read where the build writes them** (`junit-files`),
  because Surefire and Gradle write one JUnit file per class and a slot keeps
  the ones earlier runs wrote: a report whose stamp hasn't changed since the
  stage started is an earlier run's and is left out. Until 2.0.0, stages copied
  reports into a directory of their own (`FUN_CI_REPORT`); a copy took the
  earlier runs' reports along, so a renamed test's old failure, or the last
  run's failures after a build that broke before the tests, read as this run's.
- **Presets are data, one YAML file each** (`lib/fun_ci/evidence/presets/`),
  in the shape of an entry a project would write, so adding a stack adds a
  file. None ships without the recorded output of a real failing run of its
  tool, made in a pinned Docker image by `script/record_evidence_fixture.rb`
  and kept in `test/fixtures/evidence/`.
- **Presets choose themselves.** A preset is a candidate when the worktree has
  one of its marker files, checked when the stage starts at its commit, and
  runs when its signature, a line only its tool prints, is in the output's last
  megabyte. `script/bench_detection.rb` measured about 0.04 s per signature
  over a full window, 1.6 s with all 34 presets candidates and joining the
  patterns saving nothing, and 0.2 s over the last megabyte, where tools print
  their summaries. `init` writes no lists, which would go stale when a project
  adds a tool.
- **Evidence has a budget**, 2 seconds by default (`evidence.budget`), shared by
  the configured entries and the detected presets. Built-ins run in fun-ci's
  own process and can't be killed, so they check the deadline every thousand
  lines, and every pattern is compiled with a timeout of its own rather than
  the process-wide `Regexp.timeout`, since stages run in threads side by side.
- **An overrun is looked at before the kill**, with 2 seconds of grace:
  `process-tree` names the deepest process of the stage's group still running,
  and `on: overrun` entries get the group as `FUN_CI_PGID`, for a thread dump
  or `py-spy dump`. The hook rides on `ProcessRunner::Launch`. `ps` is read in
  its BSD and procps form, and busybox's, which takes neither `-A` nor `=`.

*Revisit if* a tool prints its only signature early in an output longer than a
megabyte (then scan the window's head too); if Ruby projects ask for in-process
extractors often enough to be worth a second mechanism (then run them in a
child Ruby); or if a common stack needs longer than 2 seconds to dump its state
before the kill.

## Checking against the trunk

Problem: fun-ci said whether a commit was fine on its own, never whether it
would still be fine merged with everyone else's work. §11 of
`acceptance-tests.md` checks each run's commit against the trunk
(`lib/fun_ci/trunk/`); what the developer and agents see is in `design.md`
(The trunk).

**Decisions:**

- **A check is a fact about the run's commit, not a stage.** A fifth stage
  would put a pass or fail into the run's status and the verdict, so a
  conflict someone else caused would fail the run and break the streak.
  *Revisit if* teams ask to hold commits to "integrates cleanly" as strictly
  as to the fast suite; then `--trunk` becomes a level of `--need`.
- **Checks are rows written once per commit and trunk SHA**
  (`trunk_checks`). A check never goes stale for its pair, only when the
  trunk moves, so a new SHA makes a new row, and two processes checking the
  same pair write the same row once. A commit keeps its latest check alone:
  writing one drops the commit's others, since only the latest is read, and
  a head that stays on the board is rechecked against every new tip. What is shown (`in trunk`, `up to date`,
  `checking`, stale) is derived when read, never stored.
- **`git merge-tree --write-tree`, in memory, in a scratch object
  directory.** It needs no worktree slot, took about 10 ms here, and with
  `GIT_OBJECT_DIRECTORY` pointed at a scratch directory that borrows the
  repository's objects, leaves nothing behind (it writes the merged tree and
  conflicted blobs otherwise). It runs through `ProcessRunner`, held to 5 s
  and killed with its process group past that.
- **A merge of the tips, not a replay of each commit.** A rebase can stop on
  an intermediate commit where the merge is clean, and the reverse;
  `git replay` would do it in memory but is marked experimental.
  *Revisit if* developers hit rebase conflicts the check called clean.
- **fun-ci fetches the trunk into `refs/fun-ci/trunk/<remote>/<branch>`,
  with an empty refmap**, since without `--refmap=` git moves
  `refs/remotes/<remote>/<branch>` too, which would change what `git status`
  says and race the developer's own fetch for the ref's lock. Nothing may
  prompt: batch-mode ssh (unless the developer has an ssh command of their
  own), no askpass, a 20 s deadline. The interval is claimed in one SQL
  statement, doubling after failures up to an hour.
- **Only the main thread touches the database.** The trigger begins the check
  before the stages (resolving the trunk, claiming the fetch, starting it
  behind `ProcessRunner`'s gate so its group is recorded for a cancel),
  finishes it in a thread (waiting for the fetch, merging, checking the other
  branches' newest runs when the tip moved), and records it after the stages
  through whichever recorder it holds then, since the slow suite's fork
  closes the one it started with.
- **The notice of a first fetch is worked out before the fork**, by
  `PipelineForker`, because the post-commit hook's run is in the background
  and what it prints goes nowhere.
- **Reading never checks.** `status`, `runs`, `events` and the console read
  the recorded checks and say when the trunk has moved since; only `--trunk`
  checks again, and never fetches, so a command an agent runs never waits on
  the network.
- **The console's marker belongs to the branch.** Ruby sends it on a
  branch's newest run from the branch's latest settled check, and sends
  `trunk_conflict` and `trunk_clear` at most once a poll; the renderer
  decides nothing about which rows qualify.

*Revisit if* the trunk moves often while nobody commits, leaving the board
stale; a console timer that fetches and checks would fix that, and would be
the console's first git call.

## Daily and weekly jobs

Problem: some checks take longer than the time between commits, and a stage's
budget exists to keep feedback fast. §13 of `acceptance-tests.md` runs them as
jobs (`lib/fun_ci/jobs/`); what the developer sees is in `design.md` (Daily and
weekly jobs).

**Decisions:**

- **Commits start jobs; there is no scheduler.** fun-ci has no daemon, and a
  launchd or cron entry would be one more thing to install per platform. The
  post-commit hook's `trigger --background` starts the committing project's
  due jobs, so the hooks people already installed start them. A project nobody
  commits to runs none. *Revisit if* people want checks on projects they no
  longer touch.
- **A job is the script its commit holds, as a stage is.** A field report:
  a job ran the commit's copy of its script when the commit had one and the
  project's file otherwise, and the post-commit run listed the working tree's
  scripts, so an untracked `.fun-ci/daily/<name>.sh` ran on the next commit,
  anyone's. `Jobs::Committed` lists a commit's jobs with one
  `git ls-tree -r -z <sha> -- .fun-ci/`, judged by the rules `Jobs::Folders`
  applies to the working tree (`DiskScripts`): mode 100755 is executable, and
  so is a link, since the worktree's own check decides whether a link runs.
  `Jobs::JobExecution` runs only its worktree's copy, or nothing: where the
  commit keeps `.fun-ci/` without the script, or with it not executable, the
  run is recorded cancelled with a `not run` fact, which `why --job` prints and
  `why --job --json` gives as `evidence`, where it said `no_evidence:
  cancelled`. `schema` stays 1: no field is added or renamed, and exactly one
  of the two is set. A commit with nothing under `.fun-ci/`, or one git can't
  read, has the working tree's scripts, as a run's stages do
  (`Trigger#config_for`). The agent commands read HEAD's jobs, from the
  repository's top folder, as an agent runs from any folder of the project,
  and `cancel --job` refuses a script HEAD lacks. `check` warns by the same
  rule and passes, since such a script stops no run, and warns only where the
  trigger would also skip the script: a project whose commits keep nothing
  under `.fun-ci/` has the scripts in its folders as jobs. *Rejected:*
  recording the run failed (the job isn't broken, only absent, and a failure
  would need you); the working tree's file when the commit lacks one (the
  defect).
- **Due jobs take turns, and each job's own process waits for its turn.**
  `Jobs::Schedule` gives each job a commit starts its start, a day shared
  evenly among the project's jobs apart (or `job_spacing`, from the checkout's
  own `.fun-ci/config`, as `worktree_slots`, `clean` and `trunk` are: they say
  how this machine runs the project, while a job's script comes from the
  commit it runs), and after the
  project's latest job still running or waiting. Each is due again a period
  after its own start, so the spread holds from day to day. The forked job
  process claims the run, records it `scheduled` from its start, and waits
  there holding the job's lock, so no daemon is needed, the job is neither
  due nor started twice, and a cancel is found as for a running job. It waits
  by the wall clock, a minute at a time (`Jobs::WallClockWait`): `sleep`'s
  count stops while a laptop sleeps, which over hours would start the job
  late. A waiting job whose process died (a restart) is recorded cancelled,
  not failed, so the next commit starts it instead of a day after a start it
  never had. *Rejected:* running them strictly one after another, whose
  delays could not be shown in advance; a fixed gap of minutes, which only
  staggered the starts while the jobs' work still overlapped.
- **Jobs and the slow suite run at a lower priority than the stages**
  (`Pipeline::Priorities`): on macOS both under `taskpolicy -c utility`,
  elsewhere jobs at `nice -n 19` and the slow suite at `nice -n 10`. The
  prefix goes on the command the gated shell execs, so the pid and process
  group fun-ci records are still the script's. Measured on a 14-core Mac, a
  stage beside busy processes clamped to utility ran as fast as alone, while
  nice 10 or 19 on them changed nothing. The slow suite runs beside the next
  commit's stages, so unclamped it pushed them over their budgets: four
  loops of fixed work took 1.6 to 2.5 s beside fourteen at normal priority
  and 1.0 to 1.2 s beside fourteen clamped, 1.0 s alone. The clamp costs the
  slow suite: fourteen such loops took 2.1 to 3.3 s clamped against 1.3 to
  1.6 s unclamped, beside other agents' work at a load of 25 to 31, and 5 to
  8 s clamped beside fourteen clamped loops (a running job). macOS has no
  tier between: the background clamp took 10 to 20 s, and nice inside the
  utility band moved nothing, so there the slow suite shares with a job. It
  has minutes where the stages have seconds. On Linux, nice 19 on the busy
  processes left a stage close to its time alone, and nice 10 on the stage
  still put it ahead of them. *Rejected:* leaving the slow suite unclamped on
  macOS (the first design), which kept it off a job's band but let every
  slow suite that uses each core slow the next commit's stages.
- **A job runs its branch's head as git has it when the job starts.** A field
  report: a job waited eleven hours for its turn and tested a commit fourteen
  behind its branch. `Pipeline::Worktrees#head` reads `refs/heads/<branch>`
  alone, by one rule whether the job starts at once or after waiting; on a
  detached HEAD, or once the branch is gone, the job runs the commit that
  started it. A waiting run is recorded with the commit that started it (so
  `status` lists it there, and `events` gives `job_scheduled` that commit);
  its turn sets running, the start times and the commit it runs in one UPDATE
  guarded by `status = 'scheduled'`, so a cancel during the wait wins, and from
  then on the row names the commit it runs, which `job_started` gives. While it
  waits, the branch alone is named by `jobs`, its JSON (`commit.sha` null), `why
  --job` and the console (no `sha` in `board`). *Rejected:* the commit that
  started it (the first design's choice); `Persistence::Arrival`, fun-ci's own idea of the branch's order, which
  misses commits made without the hook; the newest commit whose stages passed,
  which ties jobs to runs; reading the head only after a wait.
- **Due is read from the repository's latest run alone**: none, cancelled, or
  started a period (24 h, 7 days) ago. A cancelled run doesn't count as a run,
  so cancelling is how a developer asks for another. A run names the
  repository it ran in (`job_runs.repository`, the git common directory
  `Worktrees#repository` reads), and every checkout of the repository reads
  the same runs (`Jobs::Checkout`, `Persistence::JobRunScope`), as the job's
  lock is already the repository's. A run kept before runs named their
  repository counts for its own checkout alone. Hiding a job stays the
  checkout's, as the console's choice there, though a run of the job in any
  checkout ends a snooze, since that run is the one its row shows.
- **The lock decides who starts a job, the database records it.** Each job
  has a lock file beside its worktree (`<state dir>/projects/<repository>-<digest>/jobs/<name>.lock`),
  held for the whole run. A process starts a job only once it holds the lock
  (non-blocking; one that can't, leaves), and then claims the run with one
  `INSERT ... WHERE` that checks it is due. Holding the lock also proves a
  `running` row of that job is dead, so it is recorded failed before the claim.
  The trigger reads which jobs are due before forking, so a commit forks
  nothing when none is; the child, under the lock, decides.
- **A job is a process of its own, forked and detached from the trigger**,
  like the slow suite, since the trigger exits when its pipeline ends. It
  forks before the pipeline opens its recorder, and opens its own connection.
- **A worktree per job**, under `Worktrees#jobs_root`, never a pipeline slot: a job
  can take hours, and a pool of two would be one for hours.
- **One budget, 24 hours, for daily and weekly jobs**, enforced by
  `ProcessRunner` like a stage's. A newer commit's run cancels pipelines only.
- **Rows in `job_runs`, apart from `pipeline_runs`**, so no query about runs
  (the board, the streak, the agent commands) can see a job. A job runs through
  the same `StageExecution` as a stage, with a recorder of its own, so its
  evidence is collected the same way; its raw output is kept beside the
  stages' under `raw-jobs/`, whose ids are its own.
- **Ruby decides the job section, the renderer draws it.** `board` carries
  `jobs` in the order shown, each with its words' facts (status, commit,
  branch, times, when due); the cursor indexes runs, then jobs.
- **The console's jobs are those of each project's newest run's commit, asked
  of git once per commit.** The console polls every second per project, so it
  can't ask git each time. `BoardData` takes each project's newest run among
  the rows it read (a page in view, plus the hidden branches it read: a hidden
  branch's run counts as any other, so hiding a branch changes no list);
  `Console::CheckoutLookup#jobs` asks git once and keeps the answer until that
  project's newest commit changes; a project whose folder is gone has none.
  When the project's newest branch is beyond the rows read (more branches need
  you than a page holds), the console lists the jobs of the newest commit read.
  *Rejected:* asking HEAD once a session, which misses a job committed while
  the console is open; the working tree's scripts (the defect).
- **Which jobs the console hides is kept in the database, per machine**
  (`hidden_jobs`, read by `Persistence::JobVisibility`, and `hidden_branches`,
  read by `Persistence::BranchVisibility`): one row a job or a branch, with
  how it was hidden and when. It is what one person finds noisy on one
  machine, so it is not in `.fun-ci/config`, which the repository tracks and
  the console never writes. Nothing but the console reads it: a hidden job
  runs, and the agent commands report it, as before. **A snooze is over when
  a run of the job began after it**: `job_runs.began_at`, set when a run
  starts running and none while it waits its turn, so a run cancelled before
  its turn never began. A run cancelled once running did begin, unlike `Due`'s
  rule, where a cancelled run doesn't count: the job came back into view
  running, and putting it out of view again when that run is cancelled made it
  come and go. A run that ran nothing, as its commit lacked the script, began,
  and ends a snooze as a run cancelled while running does. Runs fun-ci 2.4.0 and earlier kept have no `began_at`; those
  that ran or are running began when they started. That is
  asked of `job_runs` in the query that lists the hidden jobs, not noted when
  the console sees the run, so it holds when no console was open while the
  job ran, and a snooze that is over stays over whatever the job's later runs
  do. A row whose snooze is over is left where it is and replaced the next
  time the job is hidden. *Rejected:* two keys, one to snooze and one to
  ignore, with no question: `i` is beside `j` and `k`, the footer has no room
  for two more keys at 60 columns, and the question is where the two are told
  apart. *Rejected:* showing the hidden jobs whenever the cursor is among the
  jobs, which left them on screen until the cursor moved away.

## State and its lifetimes

Problem: fun-ci kept everything it ever made. The worktrees of slots the pool
no longer hands out, the turn files of branches deleted long ago, the locks of
jobs that no longer exist, the folders of repositories that are gone and the
rows of every checkout that ever ran all stayed for good. `fun-ci prune`
reached only the project it was run in, all or nothing, live caches included.
§14 of `acceptance-tests.md` gives each kind of state an end
(`lib/fun_ci/leftovers/`).

Every piece of state fun-ci makes now has one of three lifetimes:

- *Kept*: the database's rows and the raw output beside them, the record
  that agents and the console read, and the console's log. They go by rules
  of count and age, and with their checkout, never because space ran short.
- *Cached*: the project folders, their worktrees and their lock files. They
  hold nothing that can't be made again and are kept so the next run starts
  warm. Each goes once nothing will use it, and never while a process holds
  it.
- *Scoped*: a stage's folder, a waiting slow suite's ticket, a merge check's
  scratch, a command's processes. Each belongs to one process and ends with
  it; one left by a process that died is a leftover.

Two more appear in the inventory: state a fun-ci before 2.4 left, which
nothing uses any more, and state that isn't fun-ci's, which fun-ci leaves
alone.
`$STATE` is the state folder (`$XDG_STATE_HOME/fun-ci`, else
`~/.local/state/fun-ci`). The removers' kind names are classes under
`FunCi::Leftovers::Kinds`, and a policy test (acceptance-tests.md, 14.3)
holds every kind the catalogue walks to a `Kinds::<Name>` in this table.

| Kind of state | Where | Lifetime | Ends when | Removed by |
|---|---|---|---|---|
| The database | `$STATE/db.sqlite3`, `-wal`, `-shm`, `.setup-lock` | kept | never; its free space returns once a quarter of it is free | `Kinds::FreePages` (`prune --leftovers`) |
| A run and its stages | `pipeline_runs`, `stage_jobs` | kept | beyond its checkout's newest 1,000 and not a board row; its checkout gone a week | `Kinds::OldRuns`; `Kinds::GoneCheckouts` |
| A failed stage's evidence, tail, failures | `stage_jobs` columns | kept | its run beyond its checkout's newest 50 | `Persistence::Retention` as a run begins; `Kinds::OldRuns` for checkouts that no longer run |
| A stage's raw output | `$STATE/raw/<id>.gz` | kept | its run beyond its checkout's newest 10; its row gone | `Persistence::Retention`; `Kinds::StrayOutputs` |
| A job run and its raw output | `job_runs`, `$STATE/raw-jobs/<id>.gz` | kept | beyond its job's newest 10; its job gone; its checkout gone | `Persistence::JobRuns`; `Kinds::GoneJobs`; `Kinds::GoneCheckouts`; `Kinds::StrayOutputs` |
| A check against the trunk | `trunk_checks` | kept | no run of its commit left in its checkout; its checkout gone | `Kinds::OldRuns`; `Kinds::GoneCheckouts` |
| A trunk fetch's claim | `trunk_fetches` | kept | its checkout gone | `Kinds::GoneCheckouts` |
| A hidden branch | `hidden_branches` | kept | no run of it left; its checkout gone | `Kinds::OldRuns`; `Kinds::GoneCheckouts` |
| A hidden job | `hidden_jobs` | kept | its job gone; its checkout gone | `Kinds::GoneJobs`; `Kinds::GoneCheckouts` |
| The daily cleanup's claim | `leftover_sweeps`, one row | kept | never (overwritten daily) | none |
| An unfinished run or job run | its rows | scoped (its process) | its process ends; one that died is recorded failed or cancelled, not removed | `Pipeline::RunCanceller` (console, agent commands); `Kinds::DeadRuns` |
| A stage's folder | `$STATE/stages/<pid>-*` | scoped (the stage's process) | the stage ends | `Pipeline::StageExecution`; `Pipeline::StageDir.create`; `Kinds::StageFolders` |
| A project folder and its record | `$STATE/projects/<repo>-<digest>/`, `repository` | cached | its repository gone a week; no worktree in it and nothing used a week | `Kinds::GoneRepositories`; `Kinds::BareFolders` |
| A slot: worktree, lock, waiting mark | `projects/*/worktrees/slot-N`, `slot-N.lock`, `waiting/slot-N.lock` | cached | beyond the pool and untaken a day; its repository gone | `Kinds::SlotsBeyondPool`; `Kinds::GoneRepositories`; `fun-ci prune` |
| A job's worktree and lock | `projects/*/jobs/<name>`, `<name>.lock` | cached | its job in no checkout and no branch, untaken two weeks; its repository gone | `Kinds::GoneJobs`; `Kinds::GoneRepositories`; `fun-ci prune` |
| A branch's turn files | `projects/*/slow/<16 hex>.lock`, `slow/<16 hex>/` | cached | no slow suite of the branch for a day | `Kinds::BranchTurns`; `fun-ci prune` |
| A waiting slow suite's ticket | `slow/<16 hex>/<place>-<id>.lock` | scoped (the waiting slow suite) | its wait ends; its process died | `Pipeline::TurnQueue`; `Kinds::BranchTurns` |
| Folders of fun-ci before 2.4 | `<git common dir>/fun-ci/`, a folder with no `.git` at its top | none: left over since 2.4 | found | `Kinds::LegacyFolders`; `fun-ci prune` |
| git's entry for a fun-ci worktree | `<git common dir>/worktrees/<id>` | cached, with its worktree | its worktree removed | `git worktree remove` as fun-ci removes the worktree; git's own prune for a moved repository's |
| The fetched trunk tip | `refs/fun-ci/trunk/<remote>/<branch>` | cached | with the repository (left: one per trunk ever configured) | none |
| A merge check's objects | `Dir.mktmpdir("fun-ci-merge")`, temp folder | scoped (the check) | the check ends | `Trunk::Git`; the OS for a killed process's |
| `fun-ci extract`'s scratch | temp folder | scoped (the command) | the command ends | `Evidence::ExtractCommand` |
| The git-lfs pre-push hook's ref list | `mktemp`, temp folder | scoped (the hook) | the hook ends | the hook's `trap` |
| A command's processes (stage, job, trunk fetch, extractor) | its process group | scoped (the command) | it ends: the rest of its group is killed; cancel or overrun: the group and its escapees | `Pipeline::ProcessRunner`, `Pipeline::GroupKill`, `Evidence::CommandRunner` |
| The background run, slow suite, job and cleanup processes | processes | scoped | their work ends | themselves; `Pipeline::RunCanceller` cancels |
| The console's log | `<checkout>/.fun-ci/console.log` | kept | newest half kept once past 1 MB, at console start | `Console::ConsoleLog` |
| Stages' own temp files | the temp folder (`TMPDIR`) | not fun-ci's: the project's tools make them | the OS empties it (macOS: files older than 3 days) | the OS |
| `$STATE/fun-ci.db` | state folder | not fun-ci's: no version made it | none | left; the user's to delete |

Not state: `.fun-ci/` scripts and config (`init`), the hooks
(`install-hooks`), `.fun-ci/.gitignore` (console). These are the project's
files.

**Decisions:**

- **fun-ci's entries in a project folder are known by exact name; anything
  else there is the project's.** A project's own scripts put entries beside
  fun-ci's: a CI script that links sibling repositories into the parent folder
  of whichever checkout it runs in puts its links in `worktrees/` when it runs
  in a slot, and in `jobs/` when it runs in a job. `fun-ci prune` once
  globbed `jobs/*` and took such a link for a job's worktree: it removed the
  link and left a lock file named after it. So fun-ci claims only these,
  under `projects/<repository>-<digest>/`:
  - `worktrees/slot-<N>` folders and `worktrees/slot-<N>.lock`;
  - `worktrees/waiting/slot-<N>.lock`;
  - `jobs/<name>` folders whose `.git` file names the repository, and
    `jobs/<name>.lock`, `<name>` being a job's name (`Jobs::Folders::NAME`);
  - `slow/<16 hex>.lock`, and `slow/<16 hex>/` with its tickets
    (`<place>-<id>.lock`, each made as `<place>-<id>.lock.<pid>.new`, then
    renamed);
  - `repository`, the record.

  A lock file is empty or holds a pid. Anything else is the project's and
  stays, and so does the folder holding it.
- **Removing a lock file never leaves two holders.** A taker opens a lock
  file, then locks it. A remover that unlinked the file between the two would
  leave that taker holding a file no path names, while the next taker made a
  new file and locked that one. So a taker (`Pipeline::LockFile.take`) checks
  after its lock that the path still names the file it holds (device and
  inode) and starts again when it doesn't; a remover
  (`LockFile.remove_if_free`) locks without waiting, removes the thing the
  lock guards, and unlinks the path while it still holds the lock. Every taker
  goes through it: the pool's slots, the jobs, the branches' turns and the
  waiting marks. A branch's queue folder is not guarded by the branch's turn
  lock: a slow suite enters its ticket before it takes the turn, and lets the
  turn go while it waits. So a remover takes each free ticket through
  `LockFile.remove_if_free`, then removes the folder with `rmdir`, which fails
  while any ticket is in it, and only then the lock. A folder that is not
  empty stays, and so does its lock. fun-ci makes a lock file only for an entry it can name as its
  own. *Rejected:* a lock over each project folder, which would put every
  slot, job and turn of a project behind one lock.
- **A project folder names its repository.** A folder's name is the
  repository's name and a digest of its git directory, which can't be read
  back, so a folder whose repository was deleted stayed for good, and only a
  worktree's `.git` file said whose it was. Each folder now holds a file,
  `repository`: the real path of the repository's git directory (the common
  one its worktrees share), the string its digest is made from. The three
  takers of a project's locks (`Workspaces.for`, `Trigger#with_slow_turns`,
  `Jobs::JobFork#site`) write it before their first lock when it is missing or
  different. It is trusted only when its digest is the folder's name, so a
  copied record names nothing. A file and not a table, since it lives and goes
  with the folder.

  Folders fun-ci 2.5.0 made have no record. They are traced through a
  worktree in them (`worktrees/slot-<N>/.git` or `jobs/<name>/.git`, a file
  holding `gitdir: <git directory>/worktrees/<id>`), checked the same way
  against that path and its real path. A 2.5.0 folder holding only locks stays
  untraced until its repository's next run writes the record; meanwhile it can
  only go as a folder with no worktree (`Kinds::BareFolders`).
- **A path is gone when stat says it doesn't exist, it isn't under
  `/Volumes`, `/media`, `/run/media` or `/mnt`, the nearest path above it
  that exists is a folder with entries, not a link, and nothing kept of it
  was used for a week.** A disk that isn't mounted leaves its repositories
  missing: under the mount roots, under the empty folder it mounts on
  elsewhere, or behind a link that leads nowhere for now, so each of those
  keeps them. Any other answer from stat (no permission, a stale network
  handle, an I/O error) or a nearest folder that can't be listed means
  fun-ci can't tell, and what it can't tell is never gone (`Gone.path?`,
  through the `Leftovers::LocalDisk` port). The week keeps a checkout moved away
  and back. For a folder, used
  means the newest change among its lock files, queue folders and record (the
  pool and the jobs stamp a lock as they take it). For a checkout's rows, it
  means its newest run, job run or trunk check. A repository that moved is a
  new one to fun-ci, with a new digest and a new folder; its old folder goes
  as a gone repository's, a week after its last use. *Revisit if* people keep
  repositories on a disk mounted inside a folder that holds other entries,
  which looks gone while away.
- **The leftovers are a catalogue of kinds, walked in one order**:
  `StageFolders`, `DeadRuns`, `GoneRepositories`, `BareFolders`,
  `BranchTurns`, `SlotsBeyondPool`, `GoneJobs`, `LegacyFolders`,
  `GoneCheckouts`, `OldRuns`, `StrayOutputs`, `FreePages`. Each kind finds its
  leftovers after the kinds before it removed theirs, and a path at or under
  one an earlier kind listed is not listed again, so the total never counts a
  byte twice. The kinds that take a whole project folder come before those
  that take entries inside one, so a folder that goes whole is listed once,
  as a folder. Dead runs are recorded before any row goes, since the
  kinds that delete rows take only final runs; those kinds come before
  `StrayOutputs`, which takes raw output whose row is gone; and `FreePages`
  comes last, to give back the space the others freed. A kind removes only
  the leftovers it listed, so the cleanup names every byte the dry run counted:
  `OldRuns` trims a checkout's evidence and raw output past retention but
  leaves raw output whose row is gone to `StrayOutputs`, and `GoneJobs`
  leaves the job runs of a checkout `GoneCheckouts` takes to that kind. A
  leftover in use is skipped and named, and an error removing one is reported while the others
  go on. A worktree in use as a cache is never a leftover.
- **`fun-ci prune` keeps its meaning, and `--leftovers` reaches the whole
  machine.** Plain `prune` removes this project's worktrees, refused while one
  is held, and now also fun-ci's other entries in its folder (locks, waiting
  marks, turn files, the record) and its old `.git/fun-ci/`, and only those.
  `<git common dir>/fun-ci` is fun-ci's old folder only while it is a folder,
  not a link, with no `.git` at its top (`Leftovers::LegacyPlace`): a bare
  repository that holds its worktrees may hold one named `fun-ci` there, and
  neither command lists or touches anything in it.
  It removes each worktree with `git worktree remove`, not
  `git worktree prune`, which would also drop the user's own entries for
  worktrees on a disk that isn't mounted. `prune --leftovers` takes every
  leftover on the machine, from any directory, and never a worktree in use as
  a cache. `--dry-run`, with either, lists them with sizes and changes
  nothing; it opens the database without migrating it and makes no folder or
  lock file, so it writes nothing at all. Sizes are those `du -h` gives, from
  `lstat`'s blocks, never following a link. *Rejected:* `--json`, since `prune` is not among the agent commands
  and its listing is for a person deciding; a second format would be a
  contract with no reader.
- **Once a day, a background run starts the cleanup.** fun-ci has no daemon
  (Daily and weekly jobs), and a repository that is gone never triggers again,
  so the cleanup covers the machine and starts from the first background run
  of the day: the process of `fun-ci trigger --background` (the post-commit
  hook's, and `wait`'s), after its foreground stages and once its trigger has
  closed (`PipelineForker.run_in_child`). It starts
  `fun-ci prune --leftovers --daily` in a process group of its own with its
  output thrown away, and the trigger doesn't wait for it: by then the push
  has its verdict and the trigger command has returned. The background run's
  own process waits, and kills the cleanup's group after five minutes, so a
  git command stuck on a disk that stopped answering leaves nothing behind.
  A process that holds the database's write lock runs at fun-ci's own
  priority, never the jobs' (`Pipeline::Priorities`), on every platform:
  every other connection waits for that lock at most 5 s before a write is
  dropped. The cleanup holds it for each batch it deletes. Timing each
  transaction of `GoneCheckouts` and `OldRuns` on a copy of a real database
  gave 0.27 s at most on an idle Mac, 0.59 s under `taskpolicy -c utility`
  beside a gate, and 14 s under `nice -n 19` on Linux with every core busy.
  The command claims the day in one UPDATE of the single row in
  `leftover_sweeps`, as a trunk fetch claims its interval, starts no removal
  after 60 s, leaves the free pages, and keeps the bytes it removed, how many
  errors it met and the first error's line in that row, which the dry run
  shows. The migration stamps the row with its
  own time, so a new or upgraded state is first cleaned a day later, and no
  test's fresh database starts one. *Rejected:* `Retention.apply`, which is
  on the trigger's path, works per project and can't reach a gone
  repository; the console's start, which would clean up only for people who
  open the console; and the foreground `fun-ci trigger`, which a person or CI
  waits on.
- **A checkout keeps its newest 1,000 runs, and loses them all once gone.**
  `OldRuns` keeps each checkout's newest 1,000 runs and the newest run of each
  of the 20 branches its board can show, and deletes older final runs only as
  whole groups of a branch and a commit, so each remaining commit keeps its
  first run and its place (`Persistence::Arrival`). Then go the trunk checks
  of commits with no run left in that checkout, and the hidden rows of
  branches with none. Evidence beyond the newest 50 runs and raw output beyond
  the newest 10 go when a run begins (`Persistence::Retention`), and through
  `OldRuns` for checkouts that no longer run. Each reader of runs holds under
  this: the board's rows and the streak's page stay, `runs -n` and `events`
  read the newest, trunk checks are keyed by commit and trunk SHA, `status`
  and `why` of a deleted commit say it has no run, `wait` on one runs it
  again, and the stale canceller touches only active runs, which never go.

  A checkout gone by the rule above loses every row (`GoneCheckouts`): its
  runs (stage rows first, since the foreign key has no cascade), trunk checks,
  trunk fetch claims, job runs, hidden rows and raw output. That waits until
  none of its runs or job runs is unfinished, and works in transactions of at
  most 100 rows, so a stage's write never waits long. A missing path alone is
  not enough: a disk away for a few days, or a checkout moved away and back,
  would lose its history.
- **The database file shrinks only when a person asks.** Free pages are
  reused, and the rules above bound the rows. `prune --leftovers` runs VACUUM
  when at least a quarter of the pages are free and no run or job is active
  (`FreePages`); `--daily` never does, since VACUUM needs the database to
  itself and a stage's write waiting past the 5 s busy timeout would lose its
  record (`couldn't record this run`).
- **Nothing a command leaves in its process group outlives it.** At a normal
  end, `ProcessRunner` kills the rest of the command's group, for a stage, a
  job and the trunk fetch alike, and `Evidence::CommandRunner` does the same
  for an extractor's. A group's id can't be reused while the group has
  members, so the kill reaches no stranger. Jobs too: a member left behind
  inherits the job's lock and keeps the job running, so it is never due
  again. Once a leader's output closes it is waited for only for the budget
  left, and one still running then is an overrun. A process that started a
  session of its own is left alone, since that is the deliberate way to keep
  a daemon.
- **A run names a process only while the id can be that process's.** A
  cancel signals the ids a run recorded, so each is forgotten as its process
  ends: a stage's or job's group as the command ends, before the evidence,
  the forked slow suite once its stage's end is recorded. An id may be handed
  out again once its process is reaped, so the trunk fetch's shell is left
  unreaped, a zombie that holds the id, until the run has forgotten its group
  (`Pipeline::TrunkRun#finish`). Ruby can't read a status without reaping, so
  the shell says git's exit code on a pipe of its own, which git doesn't
  inherit (`Trunk::FetchEnding`). A run that recorded a slot's lock is alive
  only while the lock is held and no run recorded the lock after it
  (`pipeline_runs.slot_order`), since the pool hands a free slot to the next
  taker. Two gaps of milliseconds stay: an id can change hands between the
  process table read for a cancel and its kill, and a stage's leader, reaped
  as it ends, leaves an id that is free once its group is empty while the
  stage's row names it, until the stage's end is recorded.
- **fun-ci leaves the temp folder to the projects' tools and the system.**
  The temp files stages make belong to the projects' tools, which make the
  same files when someone runs the suites by hand. Pointing stages at a temp
  folder of fun-ci's, per stage, per run or per slot, costs tools something
  they rely on: a cache kept there starts cold every stage or every run; a
  daemon that outlives a stage loses its socket or files; and a path under the
  state folder is longer, against the 104-byte cap on socket paths that this
  repository's own suite already works around. The system already empties
  the folder: macOS removes files older than three days from it every day
  (`dirhelper`). fun-ci's own temp files, a merge check's objects and
  `fun-ci extract`'s scratch, go when their command ends.
  *Revisit if* a measurement shows stages fill the folder faster than the
  system empties it.
- **Two things stay.** The fetched trunk tips under `refs/fun-ci/trunk/`: there
  is one per trunk ever configured, and checkouts and branches may name
  different trunks, so fun-ci can't tell one is unused; they end with the
  repository. And a `fun-ci.db` in the state folder: no version of fun-ci's
  code names that file, so it isn't fun-ci's to remove.

## Quality standards (from intent-record)

- `rake` (default) is the gate: the Ruby tests, the Rust tests, the binary
  contract, RuboCop and Clippy; CLAUDE.md lists the lanes and a test holds the
  list. The mutation lanes (`rake mutation`, `rake mutation:rust`) run in CI
  nightly, each only when a file it depends on changed since its last
  finished run (`.github/workflows/mutation.yml`), since they take hours and
  commits come more often than that. The mutants in a commit's own lines run
  in the slow stage of this repository's own fun-ci pipeline.
- RuboCop: `Metrics/MethodLength` 7, `Metrics/BlockNesting` 2 (count blocks),
  `Metrics/ParameterLists` 4. Existing fun-ci limits stay: 150 lines per file,
  4 instance variables per class.
- Clippy: `-D warnings`, `pedantic`, `too-many-lines-threshold = 15`,
  `too-many-arguments-threshold = 4`, `cognitive-complexity-threshold = 10`.
- Mutation: mutineer ≥ 90 (Ruby), cargo-mutants ≥ 90 % caught (Rust, computed
  from `mutants.out/outcomes.json`).
- CI matrix: Ruby 3.2, 3.3, 3.4, 4.0, with the Rust release pinned in
  `renderer/rust-toolchain.toml` everywhere, so Clippy says the same on every
  machine.
- Every new gate lands with a commit that shows it bites (deliberate violation,
  gate fails, violation reverted).
- Tests are deterministic: injected clocks and runners, no sleeps, no polling.
- Tests are confined: temp dirs only, never `ENV`/home, guards fail the suite.
- **Deviation from intent-record:** no blanket no-subprocess rule — fun-ci is a
  process and git orchestrator. Tests that spawn processes or use real git live
  in `test/integration/process/` and only touch temp repositories; a Prism scan
  and a runtime guard enforce that no other test spawns.
- The renderer protocol has one set of contract fixtures
  (`contract/fixtures/*.jsonl`) that both suites read: Ruby asserts it *emits*
  them, Rust asserts it *accepts and renders* them. One `rake contract:binary`
  lane drives the real binary from Ruby and is part of `rake default`.
- Gemspec publishing metadata is pinned by a test (already true); `spec.files`
  comes from `git ls-files`.

## Visual changes are reviewed snapshot diffs

The Rust renderer reached parity with the Ruby one by replaying the same
scenarios through both and comparing cell grids (text, colour and attributes)
through the `vt100` crate; then the Ruby renderer was deleted. Since then the
scenarios in `contract/scenarios/` are `insta` snapshots owned by the Rust
suite, and a visual change is a snapshot diff a human reviews in the headless
PNGs and accepts on purpose.
*Revisit if* snapshots churn so often that review stops being real.

## Polishing the console with agents

Planned in §6 of the acceptance tests. There is no loop runner: polishing is
something one agent does in an ordinary session, following a guide that
suggests how to work in passes. The guide will be a project skill,
`.claude/skills/polish-console/`, so it loads only when an agent is asked to
polish, rather than into every session.

One pass renders the scenarios headless, evaluates them against the rubric,
takes the finding with the most impact, tries candidate fixes for it, keeps
the best one or none, and commits. The agent runs passes until no open finding
is above the rubric's threshold, or it reaches the number of passes it was
given, and then hands the snapshot changes to a human.

**Decision: a fresh subagent evaluates each pass.** An agent that has just
changed a scene knows what it meant the change to do, and tends to see it done.
So where the harness has subagents, the guide has the agent delegate each
pass's evaluation to a new one, which gets the renders, `stats.json` and the
rubric, and neither the diff nor the code, and which never edits. Where there
are none, the agent evaluates at the start of the pass, before it opens any
scene code. Candidate fixes can be delegated too, one subagent per candidate
value, each in a worktree of its own, so a sweep is rendered side by side.
*Revisit if* evaluations by the agent itself turn out to agree with fresh
ones, which would make the delegation cost with nothing to show for it.

**Decision: the evaluator sees ordered PNG frames, never a GIF.** Claude's
vision input uses only the first frame of an animated image, so a GIF would let
the evaluator judge motion it never saw. Headless mode renders every frame of a
scenario to PNG, with a contact sheet, the cell grid per frame
(`frames.jsonl`) and measurements (`stats.json`: luminance, dark space, hue
spread, cells changed and bytes per frame) that explain what looks wrong.
Background in [`research/llm-tui-iteration.md`](research/llm-tui-iteration.md).
*Revisit if* the evaluator moves to a model that takes video at every frame.

- **Objective gates** in `rake`, from every scenario at 60, 80, 120 and 200
  columns: nothing wider than the terminal, one-shot animations end within
  their frame count, consecutive frames differ, bytes per frame within budget,
  the rows and footer never overdrawn by an animation, every PNG decodes at the
  expected size.
- **The evaluator** reads those inputs and a rubric, and writes findings, one
  per item, each tied to a scenario and a frame range or region. It never
  edits. The rubric follows the two goals: an animation that reports state
  must read at a glance, and decoration must never hide status.
- **The fix** takes the highest-impact finding and tunes like a sweep:
  name the parameters in the scene's code that bear on it, change one at a
  time, compare labelled candidates, and mark the finding `needs-design` when
  no parameter can fix it because a mechanism is missing.
- **A human approves** every snapshot change after watching it in a real
  terminal, since headless output can't show how the terminal's font and
  repaint behave. An agent can propose aesthetics; it can't approve its own.
