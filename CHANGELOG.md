# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [2.6.0] - 2026-12-17

### Added
- Once a day, a background run removes fun-ci's leftovers on its own with
  `fun-ci prune --leftovers --daily`, after its lint, build and fast suite
  finish. It doesn't reclaim the database's free pages, starts no new removal
  after its first minute, and is stopped after five. The first one runs a
  day after you start using 2.6.0.
  `fun-ci prune --leftovers --dry-run` ends with the last one
  (`Last daily cleanup: 2026-12-14 09:12, removed 3.0M`), and a background
  trigger warns on stderr when the last one kept an error or didn't finish.
- `fun-ci prune --leftovers` removes the leftovers `--dry-run` lists, from any
  directory, printing each line as it goes. It skips and names one in use,
  reports an error removing one and goes on, and never removes a worktree in
  use as a cache or anything fun-ci didn't make.
- `fun-ci prune --leftovers` removes the worktree slots a repository's pool no
  longer hands out, with git's entry for each, its lock and its waiting mark.
  A slot is one when it is numbered at or past the largest `worktree_slots`
  any checkout of the repository sets (2 where none does) and nobody has taken
  it for a day. `--dry-run` lists them.
- `fun-ci prune --leftovers` removes the rows of a checkout that is gone, with
  its raw output, once nothing of it has run for a week and none of its runs is
  unfinished, and raw output files whose stage or job run is gone. A checkout
  that may be on a disk that is away (under `/Volumes`, `/media`, `/run/media`
  or `/mnt`, or under an empty folder) stays, and so does one fun-ci can't
  read.
- `fun-ci prune --leftovers` takes the folder of a repository that is gone,
  and a project folder that holds no worktree, once nothing in it has been
  used for a week. It removes only fun-ci's entries there: anything of the
  project's stays, and so do the folders holding it. A repository that may be
  on a disk that is away (under `/Volumes`, `/media`, `/run/media` or `/mnt`,
  or under an empty folder) is not gone, nor is one fun-ci can't read.
- `fun-ci prune --leftovers` removes a checkout's final runs beyond its newest
  1,000 (a commit's runs together, and never a run of one of the 20 branches
  the console shows), with their trunk checks and hidden branches, and the
  evidence and raw output kept past the newest 50 and 10 runs of a checkout
  that no longer runs. It gives back the database file's free pages once a
  quarter of the file is free and no run or job is active.
- `fun-ci prune --leftovers` removes a daily or weekly job you deleted: its
  worktree, its lock and its runs, once no checkout of the repository and no
  local branch has its script and it hasn't run for two weeks. A job that
  only another branch still has stays.
- `fun-ci prune --leftovers` removes fun-ci's own entries from the `fun-ci/`
  folder that fun-ci before 2.4 kept in a repository's git directory, and the
  folder once it is empty. The dry run lists it by its full path. A worktree
  named `fun-ci` in that place, in a bare repository that holds its
  worktrees, is yours, and neither `prune` command touches it.
- `fun-ci prune --dry-run` lists the entries `fun-ci prune` would remove in
  the project, each with its size, and then the total. It removes nothing.
- `fun-ci prune --leftovers --dry-run` lists fun-ci's leftovers in its state
  folder, each with its size and the reason it is a leftover, and then the
  total. It changes nothing: no file is removed and no database is made or
  written. It lists the turn files of branches idle for a day and the folders
  of stages whose process is gone.

### Changed
- `fun-ci prune` removes fun-ci's other entries in the project as well as its
  worktrees: the locks, waiting marks, turn files and the record in the
  project's folder, and the entries an older fun-ci kept in `.git/fun-ci/`. It
  prints the number of worktrees removed, and still refuses while a run or a
  job holds a lock. It no longer runs `git worktree prune`, so git keeps its
  entries for your own worktrees on a disk that isn't mounted. A job's folder
  that is a link, and anything else in the folder that fun-ci didn't make,
  stays.
- A stage's processes still in its group when the stage ends are ended with
  it. A process that has started a session of its own by then stays, so a
  daemon a stage starts keeps running.
- An extractor's child still printing after its command exits is ended at
  once. Its output within the short drain after the command is lost,
  unless it is in a session of its own.
- On macOS the slow suite now runs under `taskpolicy -c utility`, like daily
  and weekly jobs, so a slow suite that uses every core no longer pushes the
  next commit's lint, build or fast suite over budget. In exchange, the slow
  suite runs slower when the machine is busy, and slower still while a job
  runs, because macOS has no priority level between the two.
- fun-ci now requires rexml 3.4.2 and sqlite3 2.10.2 or newer, the first
  versions with every published security advisory fixed. `gem install`
  fetches them if you only have older ones.
- Daily and weekly jobs come from the commit, as stages do, so a job script
  you haven't committed no longer runs. `fun-ci jobs`, `status`, `why --job`,
  `cancel --job` and the console leave it out, and `fun-ci check` warns about
  it without failing. Before, an untracked `.fun-ci/daily/<name>.sh` was
  listed as due, and the next commit by anyone ran it. If a commit has
  `.fun-ci/` but not the job's script, or the script isn't executable, the
  job runs nothing and stays due, and `fun-ci why --job` says why. Projects
  that keep `.fun-ci/` out of git still run the scripts in their folders. A
  job snoozed in the console reappears once a run of it finds no script.
- `fun-ci prune` now rejects unknown arguments with a usage error and exit
  code 64, like the other commands. It used to ignore them and remove the
  worktrees anyway.
- If you installed the renderer with `cargo install`, update it along with
  the gem. A job waiting its turn no longer names a commit, since it tests
  whatever its branch's head is when the turn comes. A renderer older than
  2.6.0 draws such a job with a stray space after the branch name and asks
  `Cancel <job> ()?`. The platform gems bundle a matching renderer.

### Fixed
- A run handed a slot whose worktree was left half removed now makes the
  worktree again and runs. Before, every run in that slot failed with a git
  error until the folder was deleted by hand. git leaves a worktree that way
  when it meets a read-only folder in it, such as Go's module cache, or when
  its removal is killed part way.
- A run handed a slot that git refuses to check out in, as a git that died
  leaves one with its index locked, makes the worktree again and runs.
  Before, every later run in that slot failed until `index.lock` was removed
  by hand.
- `fun-ci prune` now removes a worktree that contains a read-only folder,
  such as Go's module cache. It used to leave that folder behind and report
  the worktree as removed.
- A run whose worktree git can't check out, because the disk is full or git
  may not write there, fails: its lint and build are recorded failed without
  running, `fun-ci status` and `fun-ci why` say they didn't run and give
  git's message, and `fun-ci trigger` gives the reason in one line on stderr and
  exits 1. It used to print a backtrace and leave the run waiting until a
  newer commit on its branch cancelled it. A daily or weekly job whose
  worktree can't be checked out likewise says it didn't run, where it used to
  say fun-ci couldn't collect its evidence.
- A commit keeps its latest check against the trunk alone. Every run checked
  each other branch's head against a new trunk tip and added a row for it, so
  a head that stayed on the board collected a row for every tip the trunk
  reached, though only the latest is ever read.
- A daily or weekly job runs once a day or once a week per repository, from
  any of its checkouts. Each git worktree of a repository, such as one
  an agent makes for a task, used to find every job never run and start it
  again. `fun-ci jobs`, `status`, `events` and the console show the job's
  latest run in any checkout of the repository.
- A daily or weekly job tests its branch's newest commit as it starts. Before,
  a job that waited its turn ran the commit that started it, hours old. One
  waited eleven hours and tested a commit fourteen behind its branch. On a
  detached HEAD, or once the branch is gone, it runs the commit that started
  it. While it waits, `fun-ci jobs`, `why --job` and the console name its
  branch alone, and `jobs --json` gives `commit.sha` null. `status` lists it
  under the commit that started it, and `fun-ci events` gives `job_scheduled`
  that commit and `job_started` the one it runs.
- The evidence of a failed stage in a run beyond the newest 50 of a checkout
  is dropped with the run's output. It was kept, and grew the database.
- The console's log, `.fun-ci/console.log`, no longer grows without end: past
  1 MB, the console keeps its newest half when it starts.
- A run whose process died is recorded. Its stages that were still `running`
  are recorded failed, with evidence saying their process died, and the run is
  settled. A run cut short, with no stage left unfinished (it died before any
  stage began, or between stages), is recorded cancelled. The console and the
  agent commands record such runs, as they already did for a slow suite whose
  process died. So does `fun-ci prune --leftovers`, and its dry run lists
  them. Before, such a stage stayed `running` for weeks.
- Cancelling a run that never got a worktree slot no longer signals its
  trigger's process id once that process is gone. The run is recorded
  cancelled, and nothing is signalled unless `ps` shows the id still held by a
  process that had started by the time the run was recorded. Before, a newer
  commit could kill the process given that id since.
- A run no longer names a process once that process is done, so cancelling it
  later signals no process id the system may have handed out again. A failed
  stage's or job's process group is forgotten as the command ends, before its
  evidence is collected. The forked slow suite's process is forgotten once its
  stage's end is recorded. The trunk fetch's process is kept unreaped, which
  keeps its id, until the run has forgotten it.
- Cancelling a run whose worktree slot a later run took no longer signals the
  run's processes: only the run that took the slot last can hold it. Before,
  the slot's lock being held made every run that had recorded it look alive.
- The trunk check is now recorded even when fun-ci hits an internal error
  while running a stage.
- When fun-ci fails to record the process id of a stage or job, its shell now
  exits straight away. It used to sit idle until the trigger exited. Either
  way, the stage or job never ran.
- `fun-ci check` no longer tells you to take fun-ci out of a `pre-commit` hook
  that only runs a script kept in `.fun-ci/`. It warned whenever the hook's
  text held `fun-ci` anywhere, a path included. It now looks for fun-ci as a
  command.
- On macOS, cancelling a run, stopping a stage or job over its budget, and
  ending an extractor's command no longer leave behind a child process that a
  script forked just as the kill arrived. A single kill of the process group
  can miss such a child, so fun-ci now repeats the kill every 10 ms, for up
  to ten seconds, until the whole group is gone. Before, a cancelled run's
  stage could keep running, and a job's leftover child could hold the job's
  lock and stop the job from running again.

## [2.5.0] - 2026-11-11

### Added
- The console can put a branch or a daily or weekly job out of view. `h` on
  a row asks how: `s` snoozes it until its next run, `i` ignores it until you
  bring it back. The footer says how many rows are hidden, `a` shows them,
  and `h` on a hidden one brings it back. This changes only what the console
  shows on your machine: the branch and the job run as before, and `fun-ci
  jobs`, `status` and `why` report them as before.
- Every line of `fun-ci events` has `at`, the time it happened in UTC: when a
  run started, a stage finished, a run finished or was superseded, a check
  against the trunk was made, and when a job was scheduled, started and
  finished. It is `null` where fun-ci doesn't know: the end of a job whose
  process died, and the scheduling of a job run kept by an earlier version.

### Changed
- A newer commit no longer cancels a run whose slow suite has started. The
  slow suite finishes, and the newer run's slow suite waits for it, shown as
  `waiting`; a newer commit still cancels one that is waiting, and when
  several wait, the newest commit's goes next. A waiting slow suite keeps no
  other branch's run from getting a worktree. On a branch that takes commits
  faster than its slow suite runs, slow suites were cancelled nearly every
  time, and a `wait --need all --follow-branch` could wait until the commits
  stopped. Now the newest commit's slow suite waits at most for the one
  already running.
- A `fun-ci wait` without `--follow-branch` whose run a newer commit cancelled
  runs the commit again, once, and waits on that run. Before, a commit landing
  before the wait first looked at the run left the agent with exit 4 and no
  verdict for the commit it asked about. A commit run again, by `wait` or by
  `fun-ci trigger`, cancels no newer commit's run, and the console's row for
  the branch stays with the newest commit.
- `fun-ci status` says which level a stage is not needed for, as in `(not
  needed for --need fast)`. Plain `(not needed)` read as wrong while a `wait
  --need all` was waiting on that very stage.

### Fixed
- The console's header rests on the run that finished last, and its lamp
  shows how that run went. Before, it took the first row on the board, which
  is the one that most needs you, so a branch that failed days ago kept the
  hazard sign and a red lamp up after every later pass. A hidden row shown
  with `a` no longer counts either.
- The console opens with the cursor on the first row. Before, it had none
  until `j` or `k`, so the keys that act on a row were missing at first
  although the block sat on a row.
- A tall console with many projects left out every passed project, counted
  beside the keys, when only some would not fit, and left the rest of the
  screen empty. It now keeps as many of their lines as fit.
- On a terminal too short for every job, the job under the cursor stays on
  screen; the rows furthest from it go first. Before, the rows below the
  screen were cut, the cursor's among them.
- With more than one project on the board, a job's row cuts its project's
  name to fit, down to its first letter, instead of dropping it, so two projects' jobs of the same name can be told apart. The question to
  cancel a job names its project too.
- A terminal 20 rows high or less, or one whose job section left no room for
  a branch, showed `No runs yet.` although there were runs. The console now
  always sends the renderer at least one run, which fits what it can of it.
- `q` and Ctrl-C quit the console while the footer asks a question too.
  Before, they were taken as no answer and did nothing.
- In the console, the cursor stays on its branch or job when the rows
  reorder. Before, it kept its place on screen, so a row that moved left it on
  another one, and an answer to `Cancel ...?` could cancel a run other than the
  one the footer had named. A question now ends once its row leaves the view or
  its run stops running.
- A job given a later turn to start is recorded as waiting from the moment a
  commit starts it. Before, it was recorded as running for an instant first,
  and anything reading the database just then, the console or `fun-ci
  events`, took it for a job that had started.
- `fun-ci runs` no longer dies with "comparison of Integer with nil failed"
  when it lists a run where the slow suite's process died and another stage
  failed or ran over its budget. The died stage is now numbered in the order
  the run's stages finished, and stages that 2.4.0 and earlier kept without
  that number get one the next time fun-ci opens its database.

## [2.4.0] - 2026-10-19

### Added
- `fun-ci COMMAND --help` (or `-h`) prints that command's usage and the
  options it takes. Before, `init`, `check`, `prune` and `console` ignored
  the flag and went ahead, `install-hooks` took it for a hook type, and the
  agent commands called it an invalid option.
- `fun-ci init --stack NAME` writes the scripts for the stack you name
  (`go`, `node_npm`, ...) instead of the one it detects.
- In a project whose stack `fun-ci init` doesn't recognise, such as a new
  one with no code yet, it writes four placeholder scripts that pass, instead
  of stopping with nothing written. `fun-ci check` warns about each one still
  in place, since that stage tests nothing.
- `clean: [public/assets, dist]` in `.fun-ci/config` names build outputs that
  git ignores and that must not carry over from another branch's run. When a
  worktree moves to a commit that doesn't descend from the one it last
  tested, fun-ci removes the ignored files under those paths first, and that
  run's lint and build get the longer budget a new worktree gets. Other
  ignored files, such as `node_modules`, stay. `fun-ci check` names a `clean`
  it can't use.
- A failed stage's evidence names the stages of the project's other runs
  that ran at the same time, as `other runs alongside: 7ed514c's slow` in
  `fun-ci why`, so a fast suite over its budget beside another commit's slow
  suite says so.

### Changed
- fun-ci's worktrees, the runs' slots and the jobs', move out of `.git/` into
  fun-ci's state directory (`~/.local/state/fun-ci/projects/`). Under
  `.git/`, Vite's default `fs.deny` refused to serve test files, so a Vitest
  suite with a browser-like environment failed in fun-ci and nowhere else.
  The first run after upgrading makes new worktrees, with the longer budget
  a new worktree gets; `fun-ci prune` removes the old ones from `.git/fun-ci/`.
- For Node, pnpm, Yarn and Bun projects, `fun-ci init` writes a `lint.sh`
  that checks the syntax of the source without the packages (`node --check`
  on `.js`, `.mjs` and `.cjs` files; `bun build --no-bundle`, TypeScript
  included, for Bun), and runs ESLint in `build.sh` after the install, when
  the project configures ESLint. ESLint in `lint.sh` ran beside the install:
  in a new worktree it ran a registry ESLint and failed on a plugin it
  couldn't find, and in a project without ESLint it always failed. A
  TypeScript project on Node gets no check of its `.ts` files in `lint.sh`;
  ESLint or `tsc` in `build.sh` covers them.
- A worktree slot nobody took for a day counts as cold, as a new one does, so
  lint and build get the longer budget there once. A second slot, used only
  when runs overlap, kept caches days old and ran a build over its budget.
  `fun-ci status` now says `(cold worktree, budget 300s)`, not `new worktree`,
  and a run in the foreground says `a cold worktree (new, just cleaned, or
  unused for a day)`.
- The console holds at most the twenty branches whose newest run changed
  last, before putting them in order, so a failure on a branch nobody has
  touched since leaves the board once twenty others have moved on, instead
  of staying at the top for good.
- `fun-ci init` refuses an option or argument it doesn't take (exit 64)
  instead of ignoring it, so a misspelt `--everything` no longer sets up
  only half.

### Fixed
- `fun-ci console` no longer dies with a `TypeError` while a project's first
  fetch of its trunk is under way.
- A run the post-commit hook starts leads a session of its own, so Ctrl-C in
  the terminal that committed, closing it, or an agent harness ending the
  `git commit` command no longer kills the run's slow suite.
- A slow suite whose process died is no longer shown as a plain failure:
  `fun-ci why` says its process stopped before it said how the stage ended,
  as it already did for a job.
- Cancelling a run, or killing a stage over its budget, also stops what the
  stage started that moved to a process group or session of its own, as
  Node's detached children do: a superseded run left Playwright's web server
  holding its port, and the next run failed on it. A child forked just as
  the group was killed is killed too.

## [2.3.0] - 2026-10-02

### Added
- A commit's due daily and weekly jobs take turns instead of starting
  together, spread evenly over the day: with four jobs, the first at once
  and each next one six hours later, and none sooner than that after a job
  still running or waiting. `job_spacing:` in `.fun-ci/config` sets the gap
  instead (`30m`, `1h`; `0` starts them together). A job waiting its turn
  says when it starts: `starts in 6h` in the console and in `fun-ci jobs`,
  `starts_at` in its JSON, `scheduled, starts in 6h` in `status`,
  `job_scheduled` in `events`. `c` in the console cancels it at
  once, as does `fun-ci cancel --job`. `fun-ci check` names a spacing it
  can't read. The console needs renderer 2.3.0 to show a waiting job; an
  older one says it is in a state it doesn't know.
- `fun-ci cancel --job NAME` stops a daily or weekly job's run, as `c` on its
  row does in the console, so an agent can too. The job runs again on the
  next commit.
- `fun-ci-renderer --version` and `--help`, for anyone who installed the
  renderer with cargo. Before, each said it "needs a value".
- `fun-ci check` warns when the post-commit or pre-push hook doesn't run
  fun-ci, instead of saying all is well while no commit is tested.

### Changed
- In a worktree fun-ci has just made, as for the first runs after install or
  `fun-ci prune`, lint and build get the slow suite's budget, since their
  caches are empty: a cold build over 30 seconds no longer blocks the first
  push. A run in the foreground says so, `fun-ci status` says `(new
  worktree, budget 300s)` on their lines, and one that still runs over shows
  the longer budget in `fun-ci why`. `status --json` gives each stage's
  `budget`.
- Daily and weekly jobs run at a lower priority than the stages: on macOS
  under `taskpolicy -c utility`, elsewhere at `nice -n 19`. Before, four due
  jobs could leave a build a fraction of the cores and push it over its
  budget. The slow suite runs at `nice -n 10` beside the fast suite, except
  on macOS, where nice has no measurable effect.
- `fun-ci init` brings the fun-ci section of `AGENTS.md` (or `CLAUDE.md`) up
  to date, so agents in a project set up with an older fun-ci learn about
  jobs and the trunk. It replaces the section from its `## fun-ci` heading to
  the next heading; before, it left any section it found as it was.

### Fixed
- `fun-ci trigger` given a short SHA, or a revision such as `HEAD`, kept the
  run under what it was given, so `fun-ci status`, `wait` and `why`, which
  look runs up by the full SHA, never found it. Runs are kept under the full
  SHA, and the daily and weekly jobs a run starts test that commit too.
- An agent that waited on each commit, as `fun-ci init` tells it to, kept
  every run it made from being cancelled by the next, so their slow suites
  ran side by side. `wait --follow-branch` no longer keeps its run going, and
  the command a commit prints, which agents are told to run, follows the
  branch. Run `fun-ci init` again to bring the section it wrote into
  AGENTS.md up to date; the old one tells agents to act on `4 superseded`.
- `fun-ci status` said `trunk unknown, the check never finished` for a run
  whose lint, build or fast suite took longer than 25 seconds, while the
  check was only waiting for them to end before it was recorded.
- In a Git LFS repository, `fun-ci install-hooks` installed nothing, since
  git-lfs had written post-commit and pre-push already, and no commit was
  tested. It now writes hooks that run fun-ci's and then git-lfs's, giving
  git-lfs the push's ref list as git sent it. In such a repository, run
  `fun-ci install-hooks` again. `git lfs install` then says the hooks exist
  and exits 2; they already run git-lfs's.
- A mistake `fun-ci check` names in `.fun-ci/config` (a wrong
  `worktree_slots` or `job_spacing`, or YAML it can't read) no longer stops a
  commit's run, which let the push through untested: the trigger names it,
  the setting takes its default, and the run goes ahead. `fun-ci check` still
  fails on it.
- YAML anchors and aliases in `.fun-ci/config` are read, so stages can share
  one list of evidence entries. Before, an alias made `fun-ci check` and
  `fun-ci trigger` die with a stack trace, and the evidence settings were
  quietly dropped. YAML that holds a value settings can't (a date, say) is
  named as the file's mistake instead of raised.

## [2.2.0] - 2026-10-01

### Added
- Daily and weekly jobs, for checks too long for a stage's budget. A script
  in `.fun-ci/daily/` or `.fun-ci/weekly/` runs at most once a day or once a
  week, started by your commits, in a worktree of its own, with 24 hours to
  finish. The console shows them in a section of their own under the table,
  and `c` cancels a running one; on a screen too short for both, the jobs
  give way to the branches. `fun-ci check` lists them.
- The console's job section needs renderer 2.2.0, which the platform gems
  bring. With an older renderer, as `cargo install` left it, the console
  works but shows no jobs.
- `fun-ci prune` removes the jobs' worktrees too.
- Agents ask about jobs: `fun-ci jobs` lists them, `fun-ci why --job NAME`
  prints what was kept about one's last run, `fun-ci status` names the jobs
  that tested the commit and any failing on another, and `fun-ci events`
  says when a job starts and finishes. The instructions `fun-ci init` writes
  for agents mention them.

### Fixed
- On a short screen, a project whose branches had all passed and were left
  out (counted beside the keys) kept its label, with nothing under it. The
  label now goes with them.

## [2.1.1] - 2026-09-30

### Fixed
- The console's legend belongs to every project, but after a failure,
  when the projects below it had folded their passed branches onto one line
  each, its lines stopped at the failed branch and it looked like that
  project's alone. They now run down to the last project, whatever it shows.
- `fun-ci --help` called the console "the admin TUI dashboard". It says what
  it is for: watching your runs as they happen, in the terminal.

### Changed
- The README's pictures of the console are drawn in a real terminal, in a
  real font, 1500 pixels wide instead of 800, and its animation is an
  animated WebP.

## [2.1.0] - 2026-09-30

### Added
- Each run checks whether its commit would merge cleanly with the trunk:
  `trunk:` in `.fun-ci/config`, or else the remote's default branch.
  `status` and `wait` print where the commit stands, with its age; for a
  conflict, the files and when and how to integrate. A conflict is not a
  failure and changes no exit code, unless you ask with `--trunk`, which exits
  6 for a run that passed but conflicts and waits for the check.
  `fun-ci why REV trunk` prints each conflicted region. `status --json`,
  `runs` and `events` carry the check; `fun-ci check` names the trunk.
- fun-ci fetches the trunk itself, at most every five minutes, into
  `refs/fun-ci/trunk/`, touching none of your refs, and says so the first time.
  `trunk_fetch: false` stops it, and `trunk: none` turns the check off.
- The console says when a branch conflicts with the trunk, `conflicts with
  main` under it, and plays a knot tying, and later untying, in the header.
  This needs renderer 2.1.0, which the platform gems bring; with an older
  renderer, as `cargo install` left it, the console works but shows no
  conflicts.
- `fun-ci --help` lists `--raw`, which it left out.

### Changed
- The console's table is new. Each branch has one row, its newest run's,
  under its project's name, and reads as one phrase: the branch, a mark each
  for lint, the build, the fast suite and the slow suite, joined into a track
  that fills from left to right (`✓─✓─◆┄·`), what happened (`the fast suite
  failed after 1.4s`, `running the fast and slow suites · 7s`) and when. A
  legend at the top of the table names each stage and says what it is for,
  with a line from each name down through every project to its column of
  marks; when there is no room for it, one line above the keys names the
  marks. What needs you, a failure, a timeout or a conflict, comes first, with
  a stripe in the colour of why, and the first of it, or the row under the
  cursor, sits in one card that breathes: wine when its row needs you, indigo
  when the cursor only rests there. Passed rows are pale, and fold into one
  line per project when nothing needs you. The header's night sky carries on
  below the table, and the keys sit on caps. On a wide terminal the table
  widens a little and sits in the middle; on a short one it folds and closes
  up before it leaves anything out, and says how many passed rows it left out.
  `c cancel` shows only when there is something to cancel.
- A stage's mark lights up and fades back when something happens to it. A
  pass glows gold and eases back to the mark's own colour, a timeout pulses
  amber twice, and a failure flares white on red and cools into the row. They
  last as long however often the console redraws; they used to run faster
  when boards arrived quickly.
- A run that ends washes its row in teal, coral or amber, draining from left
  to right, and a band of light travels along each running row.
- The failure and pass banners keep the sky behind them, take their colours
  from the table's, and name the stage in full (`>>> THE FAST SUITE FAILED
  <<<`).

### Deprecated
- `fun-ci trigger --no-validate`, the old name for `--background`, now goes
  in 3.0 rather than 2.1 as 2.0 said: removing a flag in a minor release
  would break the scripts and hooks that still pass it. It still works, and
  says so on stderr.

### Fixed
- A console row wider than the terminal, from a long branch name or a
  failure word, wrapped onto the next line and pushed the board up, hiding
  the newest run under the header. Rows are now cut to fit, the branch first,
  and never wrap; the footer too.
- A branch named in Chinese, Japanese or Korean fills two columns a
  character, but the console counted one, so its marks slid out of line with
  the other rows' and a long name ran into them. Names are now measured, and
  cut, by the columns they fill.
- `.fun-ci/console.log`, where the console notes what went wrong between it
  and the renderer, was left for `git add` to sweep into a commit. The console
  now writes a `.fun-ci/.gitignore` naming it, unless the project has one there.

## [2.0.2] - 2026-09-29

### Fixed
- In a Gradle project set up by `fun-ci init`, the fast suite could fail
  before running a test, with Gradle unable to hash a file in its own build
  directory (`build/kotlin/compileTestKotlin/...`). The fast and slow suites
  run side by side in one worktree, and both compiled the test code into the
  same place, each deleting what the other was reading. The build script now
  compiles the test code (`./gradlew assemble testClasses`), so neither suite
  has to. Maven, .NET, Elixir, Dart and Swift projects could clash the same
  way, and their scripts change too: Maven builds with `mvn test-compile` and
  runs `mvn surefire:test` and `mvn failsafe:integration-test
  failsafe:verify`, so its slow suite now runs only the integration tests
  failsafe finds (the classes named `*IT`) rather than every test again;
  Elixir compiles its test environment in the build; Dart precompiles its test
  runner and runs the slow suite from source; the .NET and Swift suites run
  with `--no-build` and `--skip-build`.
- Lint runs side by side with the build, and the lint `fun-ci init` wrote for
  Maven (`mvn verify -DskipTests`) and .NET (`dotnet format`) compiled into
  the same directories as the build. Lint now works on the source code alone.
  Maven's runs the linter the POM configures (detekt, ktlint, checkstyle or
  PMD) or else `mvn validate`, and no longer picks spotbugs, which reads
  compiled classes. .NET's checks whitespace with `dotnet format whitespace
  --folder`. Gradle's runs ktlint, spotless or detekt when the build applies
  one, and otherwise says there is none, where it ran `check`, which compiles.
  A linter that needs compiled code goes in `build.sh` or `fast.sh`.
- Which stages run side by side, and so what each may read and write, is now
  spelled out: in a new section of `docs/design.md`, in the README, in what
  `fun-ci init` prints, and in a comment at the top of each script it writes.
  Scripts already in `.fun-ci/` are left as they are, so an existing project
  picks up these fixes by editing them to match `docs/stacks.md`.

## [2.0.1] - 2026-09-29

### Fixed
- `fun-ci console` could show a blank screen and stay that way. When a new
  commit cancelled a run in the same second one of its stages started, the
  stage was recorded as ending before it began. The renderer rejected the
  negative duration and, with it, every board Ruby sent, so nothing was drawn
  while that run was listed; the only sign was a line per second in
  `.fun-ci/console.log`. Ends are now recorded to the millisecond, and a stage
  already recorded that way reads as taking no time, so an existing database
  needs no repair. `fun-ci status`, `why` and `events` no longer report a
  negative time for such a stage either.
- A commit made on a detached HEAD, as every commit a rebase replays is, was
  recorded with no branch name, so `fun-ci status` ended in "on" and the
  console showed a gap where the branch goes. Such runs are now on the branch
  `detached`, whether a hook or `fun-ci wait` started them, and runs already
  recorded without a name are renamed when fun-ci next opens its database.

## [2.0.0] - 2026-09-29

fun-ci 2.0 has two ways in. People watch a new console, drawn by a Rust
renderer in 24-bit colour, with a scene for each milestone a run passes. Coding
agents and scripts ask with new commands (`status`, `wait`, `why`, `runs`,
`events`) that answer with exit codes and keep enough of each failure to say
why it failed without running the suite again. Pipelines now run in git
worktrees at the commit they test, started after the commit rather than
before it. See "Upgrading to 2.0" in the README.

### Changed
- The hook that runs a pipeline in the background is now `post-commit`, so it
  tests the commit you just made; the `pre-commit` hook tested the commit
  before it. `fun-ci install-hooks` writes `post-commit` and `pre-push`, and
  removes the `pre-commit` hook fun-ci 1.x wrote. A `pre-commit` hook of your
  own is left alone, and if it still calls fun-ci, `fun-ci check` warns you
  to take that out. Run `fun-ci install-hooks` again to update your hooks;
  until you do, `fun-ci check` warns that each run tests the commit before
  yours.
- The pre-push hook waits for the fast verdict of each commit the push sends
  (`fun-ci wait SHA --need fast`) instead of running the pipeline again, so a
  push after a finished post-commit run goes through at once. It reads the
  commits from what git passes it, so pushing a branch other than the one
  checked out tests the right commits.
- Every pipeline runs in a git worktree of its own, checked out at the commit
  it tests, under `.git/fun-ci/worktrees/`. Before, the stages ran in your
  checkout while you kept editing it. Ignored files such as `vendor/bundle`
  stay in a worktree from one run to the next. The stage scripts come from
  the commit too, unless it has no `.fun-ci/`, in which case the checkout's
  are used. Two pipelines run at once by default; set `worktree_slots: 3` (or
  any number above 0) in `.fun-ci/config` for more.
- fun-ci keeps its database in `$XDG_STATE_HOME/fun-ci/`, or
  `~/.local/state/fun-ci/` without it, instead of under `$TMPDIR`, so every
  process of a user finds the same database, including an agent in a sandbox
  with a `TMPDIR` of its own. Runs recorded by 1.x are not carried over. The
  state directory is readable by its user alone (0700).
- A newer commit cancels an older unfinished run on its branch only in its own
  project, never a run an agent is waiting on, and never a run of the same
  commit.
- `fun-ci console` is drawn by a separate program, `fun-ci-renderer`, written
  in Rust. The gems for Linux (x86_64, aarch64, musl) and macOS (arm64,
  x86_64) include it. Elsewhere, install it with `cargo install
  fun-ci-renderer` or point `FUN_CI_RENDERER` at a copy you built; without
  it, `console` says so and every other command works as before. What goes
  wrong between the two ends up in `.fun-ci/console.log`, since the renderer
  owns the terminal.
- The console's header is a picture rather than ASCII art: soft light,
  gradients and particles in 24-bit colour across the whole width, or the
  nearest of 256 colours when `COLORTERM` doesn't say `truecolor` or `24bit`.
  Only the parts that change are sent to the terminal.
- The header plays a scene for each milestone a run passes, each milestone
  with scenes of its own, so you can tell which it was without reading: a teal
  sweep, ripple or spirit level for lint; amber blocks, gears or a ringing
  anvil for the build; a lightning strike, YAY or a jump to warp speed for the
  fast suite; fireworks, a trophy, dancing leprechauns or a sunrise for the
  whole run; an explosion or shattering glass for a failure. Scenes queue and
  each plays to its end, so a failure no longer cuts a celebration short, and
  a run gets one failure scene however many of its stages fail.
- When the scenes are done, the header rests on how the latest run went: a
  calm dusk with a tick after a pass, a pulsing hazard sign after a failure.
  Five minutes after the latest run finished it goes quiet: a starry night,
  an aurora, fireflies, a fire in a medieval stone hearth with a storm at the
  window, a moonlit island with a palm, or snowfall over pines, a different
  one every five minutes while nothing runs, with a small lamp in the corner
  that stays green after a pass and flickers red after a failure. The streak
  ("7 in a row!", or "streak broken") sits in the top right.
- The console's board fits the terminal's height and scrolls to keep the
  cursor on screen.
- The console's cancel prompt names the run it would cancel, as in
  `Cancel feat/search (d4e5f67)? y / n`.
- With no runs yet, the console suggests `fun-ci init --everything`. It used to
  suggest `fun-ci trigger HEAD`, which fails without a branch, and
  `fun-ci install-hook pre-push`, which does not exist.
- When a stage fails, `fun-ci trigger` says what to do next, such as "Fix the
  failing tests above, then try again."
- A project's colour in the console stays the same from one start to the next.

### Added
- `fun-ci status [REV]` says where a commit's run stands, stage by stage, and
  exits with a verdict an agent can branch on: 0 passed, 1 failed, 2 over
  budget, 3 undecided, 4 superseded, 5 no run, 64 usage error. `--need
  build|fast|all` says which stages must pass (fast by default), and `--json`
  prints one JSON document.
- `fun-ci wait [REV]` waits for that verdict and exits with it: as soon as the
  stages `--need` names have passed, or at the first of them to fail or
  overrun. `--within 30s` gives up undecided (exit 3). A commit with no run
  after 5 seconds gets one started. `wait` on a superseded run exits 4 naming
  the newer commit, and `--follow-branch` moves on to that commit's run.
- `fun-ci runs` lists the project's recent runs, one line each; `-n N`,
  `--branch NAME` and `--json`.
- `fun-ci events` prints the project's runs' events as JSON lines (run
  started, stage finished, run finished, run superseded); `--follow` keeps
  printing them as they happen, and `--only failures` keeps to failed or
  over-budget stages and superseded runs.
- After each commit, the hook's output ends with the `fun-ci wait` command
  that gets its verdict, and `fun-ci init` adds a short section to the
  project's `AGENTS.md` (or `CLAUDE.md` when that is the only one) telling
  agents to run it in the background.
- `fun-ci why [REV] [STAGE]` prints everything fun-ci kept about a failed
  stage: how it exited, how long it took against its budget, each reported
  failure with its whole message and its own output, what the extractors
  picked out, and the last lines of its output. `status` and `wait` end with
  a digest of it and the `why` command. `why --raw` prints the stage's whole
  output, kept for a project's 10 newest runs as its first 1 MB and last
  7 MB, compressed. The end of a failed stage's output (200 lines, at most
  64 KB) is kept for the 50 newest.
- A `junit-files` entry under `evidence:` keeps each failure in the JUnit XML
  a stage wrote (`build/test-results/**/*.xml`, `target/surefire-reports/*.xml`),
  with the output each failure printed, and leaves alone reports an earlier
  run left behind. `status --json` gives them to a program. fun-ci now depends
  on `rexml` to read them.
- Every stage script finds its stage's name in `FUN_CI_STAGE`.
- Secrets are masked before fun-ci keeps anything a stage printed: the value
  of any variable in the stage's environment whose name holds TOKEN, SECRET,
  PASSWORD, PASSWD, API_KEY, PRIVATE_KEY or CREDENTIAL (8 characters or more)
  shows as `[masked:NAME]`, and GitHub, AWS and Slack tokens, private keys and
  `Authorization:` headers as `[masked]`. `mask:` under `evidence:` adds
  patterns.
- Presets pick out a tool's failures from a stage's output, for 34 tools,
  each checked against the recorded output of a real failing run: rspec,
  Minitest, Gradle, Maven, pytest, unittest, Jest, Vitest, Mocha, Node's test
  runner, Bun, Deno, go test, cargo test, dotnet test, PHPUnit, ExUnit, swift
  test, dart test, GoogleTest, tsc, ESLint, RuboCop, Ruff, mypy, go build,
  rustc, gcc, ShellCheck, Perl's prove, and JSON logs from
  logstash-logback-encoder, Elastic's ECS encoders, pino and structlog. With
  no configuration fun-ci runs those whose marker files the project has
  (`Gemfile`, `pom.xml`, ...) and whose tool's output the failure shows;
  `fun-ci why` says why each was chosen and `fun-ci check` lists them.
- `fun-ci init` writes stage scripts for every stack a preset reads, not only
  Ruby and the JVM: rspec projects, Rust, Go, Elixir, Dart, Swift, PHP, .NET,
  Python (uv, Poetry, pip), Deno, Bun, Node (pnpm, Yarn, npm), Perl, CMake and
  make.
- A project says what else to keep when a stage fails under `evidence:` in
  `.fun-ci/config`, within a budget of 2 seconds: `grep`, `section` (with a
  `preset:`), `log-file` (what the stage wrote to a log file, and only that),
  `json-log` (records at or above a level, with the fields of a named preset or
  your own), `junit-files` (JUnit XML a build tool writes in its own place),
  and `run:`, your own extractor in any language, which gets the context as
  JSON on stdin and prints text or JSON. `detect: false` and `skip: [name]`
  turn presets off. The documents a `run:` extractor reads and prints are
  pinned in `contract/evidence/`.
- A stage that runs over budget says what it was doing: before the kill,
  fun-ci lists its processes and the deepest one still running, and `status`
  and `wait` lead with it (`fast ran over budget: running java ...
  GradleWorkerMain (9.8s)`). A `run:` entry with `on: overrun` runs then, with
  the stage's process group in `FUN_CI_PGID`, for a thread dump.
- When another stage shared the worktree while a stage ran (lint beside
  build, the slow suite beside the fast one), `fun-ci why` says so
  (`alongside: slow`), since a log file may hold both stages' lines.
- `fun-ci extract STAGE --output FILE` runs a stage's extractors against a
  saved output and prints what `why` would, so an extractor can be tried
  without making a commit.
- `fun-ci check` reports a mistake under `evidence:` or a `run:` script that
  is missing or can't be run. A mistake never stops a pipeline: the entry is
  left out and `fun-ci why` names it as a problem.
- `fun-ci prune` deletes the worktrees fun-ci keeps and has git forget them.
  It refuses, and deletes nothing, while a pipeline is running.
- `.fun-ci/console.log` notes when the console starts and stops and why it
  stopped, what it sent every ten minutes, and when the renderer stops
  reading or a frame takes a second or more to reach the terminal.
- `fun-ci-renderer --colours 24bit|256` chooses the colours to draw in.

### Deprecated
- `fun-ci trigger --no-validate` is the old name for `--background`. It works
  until 2.1 and says so on stderr.

### Removed
- The `fun-ci-trigger` and `fun-ci-tui` executables. Use `fun-ci trigger` and
  `fun-ci console`, which have done the same job since 1.0.

### Fixed
- In a pipeline started in the background, as the post-commit hook starts
  them (and 1.x's pre-commit hook did), the fast suite waited for the slow
  suite to finish before it began. It now runs beside it, so the verdict a
  push waits for comes when the fast suite is done, not the slow one.
- A commit on a branch cancelled every unfinished run on a branch of that
  name in every project, because all projects share one database. It now
  cancels only its own project's runs.
- Cancelling a stale pipeline left its stage scripts running and could let
  the old run record itself as failed after it was cancelled. fun-ci now
  records every process a run starts and stops all of them, and cancels runs
  still waiting for a worktree as well. A run that had already died is only
  marked cancelled, since the process ids it left behind may belong to
  something else by now.
- Cancelling a run from the console (`c`, then `y`) only marked it
  cancelled; its stages kept running. It now stops the run.
- A run whose fast suite failed could end up PASSED when its slow suite passed
  afterwards, and a run showed PASSED for a moment when the slow suite
  finished before the fast suite. A run's status now follows from all four
  stages, whichever finishes first.
- A slow suite whose process died without finishing left its run RUNNING for
  ever. The console now records it failed on its next poll.
- A database that stays busy, or can't be written because the disk is full,
  no longer stops `fun-ci trigger`: the stages still run, the exit code is
  theirs, and fun-ci says once that the run wasn't recorded.
- Two fun-ci processes starting at once against a database that didn't exist
  yet (the first commit and push on a machine, say) could die with `database
  is locked` or `duplicate column name: project_path`. They now take turns.
- The git hooks blocked a push when fun-ci wasn't installed, failing with
  "fun-ci: command not found". Now they say fun-ci is missing, how to install
  it, and let the push go ahead.
- Git runs hooks with variables such as `GIT_INDEX_FILE` pointing at the
  checkout. fun-ci passed them on to the git commands it runs and to your
  stage scripts, which then read the checkout's index instead of the
  commit's. They are cleared now.
- `fun-ci install-hooks` wrote into `.git/hooks` even when `core.hooksPath`
  sends git elsewhere (as husky sets it), so git never ran the hooks; and in
  a linked worktree, whose `.git` is a file, it said the project wasn't a git
  repository. It now asks git where the hooks go.
- Every stage failed in a project whose path held a space, with "cannot
  execute: No such file or directory". The stage script's path is quoted now.
- A stage that printed without end grew fun-ci's memory without end, since
  its output was held in memory. It is written to disk as it runs now.
- The phase 1 line printed lint and build in whichever order they finished.
  Lint always comes first now.

## [1.2.1] - 2026-09-20

### Bug Fixes
- `StageRunner` raised `NameError: uninitialized constant FunCi::NullRecorder`
  when built without an explicit recorder. The module reorganisation in 1.2.0
  moved `NullRecorder` under `Persistence` and the default argument was left
  pointing at the old name. The file also never required the recorder it names,
  so the constant was only ever resolvable by luck of load order.

### Changed
- The gemspec reads the version from a new `lib/fun_ci/version.rb` instead of
  loading the whole library. Loading the library pulls in sqlite3, and Bundler
  reads the gemspec before it installs anything, so `bundle install` failed on
  any machine that did not already happen to have sqlite3.
- `required_ruby_version` is now `>= 3.2`. The stated floor of 3.0 was never
  reachable: the TUI uses `Data.define`, which arrived in Ruby 3.2.

### Internal
- The cucumber suite had been broken since the 1.2.0 reorganisation, which moved
  the files and constants it loads. It runs again, `rake` runs it, and it runs
  with `--strict` so an undefined step fails instead of passing quietly.
- `StageRunner` has tests. It had none, which is how the broken default survived.

## [1.2.0] - 2026-02-23

### Bug Fixes
- Replaced unreliable `Timeout.timeout` with process groups (`pgroup: true`) and `Thread#join` for reliable time budget enforcement on lint/build/fast/slow stages
- Fixed off-by-one in TUI row truncation that caused the top pipeline row to be hidden behind the header in short terminals
- Added `Screen#height=` to clear screen on terminal height changes, preventing the header from scrolling off-screen when tmux panes resize
- Fixed header flicker by skipping `println` when animation is active
- Allowed null SHA on root commits so pipeline still runs
- Detected multi-module Gradle projects from `settings.gradle`

### Refactoring
- Extracted `TerminalInput`, `KeyHandler`, `BoardRenderer` from `AdminTui` (was 257 lines/12 ivars, now 4 focused classes all under 150 lines/4 ivars)
- Organized flat `lib/fun_ci/` into cohesive module subdirectories: `persistence/`, `pipeline/`, `setup/`, `tui/`

### Internal
- Extracted shared `ProcessRunner` module for consistent process spawning across stages
- Updated `BackgroundWrapper` to use `[output, status, timed_out]` triples instead of exception-based timeout signaling
- Truncated TUI board rows to fit terminal height

## [1.1.0] - 2026-02-22

### Added
- Multi-line ASCII art header animations for pipeline events (explosion on failure, celebrations on success)
- Looping idle starfield animation in the TUI header
- Rocket animation while pipelines are running, with flickering exhaust and parallax starfield
- HeaderAnimationManager with idle/running/event state transitions
- AnimationLibrary with 8 animation data files (explosion, success, celebrate, flash, leprechauns, yay, idle, running)

### Fixed
- Footer animations now display 8x slower so text is actually readable
- Animation refresh no longer blocks for 5 seconds between frames when no pipelines are running
- Removed stale single-line header banner that conflicted with multi-line animations
- Animation frames padded to global max width across all frames, preventing horizontal jitter

## [1.0.0] - 2026-02-21

### Added
- Four-stage local CI pipeline (lint, build, fast, slow) with strict time budgets (30s/30s/10s/5min)
- Unified CLI (`fun-ci`) with subcommands: trigger, console, init, install-hooks, check
- Pre-commit hook (background fork, non-blocking) and pre-push hook (synchronous, blocking)
- TUI dashboard with vim-style navigation (j/k/c/q), pagination, and project path display
- Project scaffolding with built-in templates for Ruby (Bundler), JVM (Gradle Kotlin/Groovy, Maven)
- SQLite persistence with WAL mode for pipeline results
- Parallel lint + build stages with background slow suite
- Smart Maven linter detection for template generation
- Stale pipeline auto-cancellation
