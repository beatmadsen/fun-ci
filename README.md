[![Gem Version](https://badge.fury.io/rb/fun_ci.svg)](https://badge.fury.io/rb/fun_ci)

# Fun-CI

Opinionated local CI that checks your code before it leaves your machine. Every commit runs lint, build, a fast suite and a slow suite on your own computer, each held to a strict time budget, so the feedback stays fast.

![The fun-ci console following a run: a rocket while it runs, then a scene as lint, the build, the fast suite and the whole run pass](docs/screenshots/console.webp)

Fun-CI has two goals. It should be extremely easy to tell whether all is well, and it should be fun. The design behind both is in [docs/design.md](docs/design.md).

There are two ways to use it, and both read the same results:

- **You watch.** `fun-ci console` sits on a second screen. Colour and motion tell you from the corner of your eye that lint passed, the build passed, the fast suite passed, or that something failed and you should look closer. A pass gets a celebration, a failure gets an explosion.
- **Your agent asks.** A coding agent can't glance at a screen, so it runs commands. `fun-ci wait` blocks until a commit's verdict is in and exits with it, and `fun-ci why` prints everything fun-ci kept about a failure, so the agent never has to rerun a suite to find the failure.

## Getting started

```bash
gem install fun_ci
cd your-project
fun-ci init --everything
```

This detects your project type, writes four stage scripts into `.fun-ci/`, installs a `post-commit` and a `pre-push` git hook, and checks the setup. It also adds a short section to your `AGENTS.md` (or `CLAUDE.md`, if that is the only one) telling coding agents the steps to take after a commit; run again after an upgrade, it brings that section up to date.

`fun-ci init` has templates for Ruby, Gradle, Maven, Rust, Go, Elixir, Dart, Swift, PHP, .NET, Python, Deno, Bun, Node, Perl, and C and C++ built with CMake or make. [docs/stacks.md](docs/stacks.md) shows how it recognises each one and the commands it writes; `--stack go` picks one by name. In a project it doesn't recognise, such as a new one with no code yet, it writes placeholder scripts that pass, and `fun-ci check` warns about each one until you replace it. Fun-CI works with any project: the stages are shell scripts, so edit them to run your project's own tools.

- `lint.sh`: linter and static analysis
- `build.sh`: compile or build
- `fast.sh`: the fast suite (unit tests)
- `slow.sh`: the slow suite (integration tests)

Each script gets the commit hash as its first argument, its stage's name in `FUN_CI_STAGE`, and exits 0 to pass. A process the script leaves running in its group ends with the stage. One that started a session of its own, as a daemon does, stays.

Upgrading from 1.x? Read [Upgrading to 2.0](#upgrading-to-20) first.

## How a run works

| Stage | Budget | Runs | Blocks |
|-------|--------|------|--------|
| Lint  | 30 s   | in parallel with build | the push |
| Build | 30 s   | in parallel with lint | the push |
| Fast  | 10 s   | after lint and build pass | the push |
| Slow  | 5 min  | in the background, beside the fast suite | nothing |

Lint and build run side by side on the commit's checkout, and then the fast and slow suites run side by side on the build's outputs, all in one worktree. Two stages running at once must not write the same files, so `lint.sh` works on the source code only and `build.sh` compiles everything the suites need, test code included. A linter that needs compiled code belongs in `build.sh` or `fast.sh`. The scripts `fun-ci init` writes keep to this; [Stages side by side](docs/design.md#stages-side-by-side) has the details.

The slow suite runs at a lower priority than the other stages (`nice -n 10` on Linux, `taskpolicy -c utility` on macOS), so the next commit's lint, build and fast suite get the CPU first. The price is a slower slow suite when the machine is busy.

A stage that overruns its budget is killed and reported as over budget, in yellow rather than red: a fast suite that takes 12 seconds has grown too heavy, which is a different problem from a failing test.

After each commit, the `post-commit` hook starts the pipeline in the background and returns at once, so a commit is never held up. The `pre-push` hook waits for the verdict of each commit you push and stops the push if lint, build or the fast suite failed. A commit whose run has already finished goes straight through. If fun-ci isn't installed, both hooks say so and let git carry on.

`install-hooks` leaves a hook another tool wrote alone, and `fun-ci check` warns that no commit is tested until that hook calls fun-ci. Git LFS's own hooks are the exception: fun-ci writes its hooks in their place, and they run git-lfs's after fun-ci's, so LFS objects still reach the remote. After that, `git lfs install` says the hooks exist and exits 2, since it accepts no hook but its own; there is nothing for it to do. `git lfs update --force` would put git-lfs's back, leaving fun-ci out, until you run `fun-ci install-hooks` again.

Each run happens in a git worktree of its own in fun-ci's state directory (`~/.local/state/fun-ci/projects/`, outside `.git/`, which tools such as Vite won't serve files from), checked out at the commit it tests, so you can keep editing while it runs. Ignored files such as `vendor/bundle` or `node_modules` stay in a worktree from one run to the next, which keeps builds quick. A worktree fun-ci has just made has none of them yet, and one nobody used for a day has them as they were then, so in such a run lint and build get the slow suite's five minutes rather than 30 seconds, and `fun-ci status` says so on their lines. A run's build outputs that git ignores stay too, and are only as right as the commit that made them, so a worktree that last tested another branch can hand a run outputs its commit wouldn't make. List those outputs in `.fun-ci/config`, such as `clean: [public/assets, dist]`, and fun-ci removes their ignored files when a worktree moves to a commit that doesn't descend from the one it last tested; that run's lint and build get the longer budget too. Two runs can go at once; set `worktree_slots: 3` in `.fun-ci/config` for more. A newer commit on a branch cancels the older run that is still going, unless a `fun-ci wait` without `--follow-branch` is watching it or its slow suite has started. A slow suite that started always finishes, and the newer run's slow suite waits for it (`waiting` in `fun-ci status`), so on a branch that takes commits faster than its slow suite runs, slow verdicts keep coming and the commits in between skip theirs. A `fun-ci wait` without `--follow-branch` whose run was cancelled anyway, because the newer commit landed before the wait first looked, starts that commit again and waits for that run. A commit run again cancels nothing, and its branch's row in the console stays with the newest commit.

Results are kept in SQLite under `$XDG_STATE_HOME/fun-ci/` (`~/.local/state/fun-ci/` by default), shared by every project on the machine. [Cleaning up](#cleaning-up) covers freeing that space and the history kept.

## Daily and weekly jobs

Some checks take longer than the time between two commits: a mutation run, a soak test, a full audit of your dependencies. Put each in a script of its own under `.fun-ci/daily/` or `.fun-ci/weekly/`, and commit it:

```
.fun-ci/daily/mutation.sh
.fun-ci/weekly/soak.sh
```

The script's name is the job's name. Like a stage, it gets the commit's hash as its first argument and passes when it exits 0, and `FUN_CI_JOB` tells it which job it is. A process it leaves running in its group ends with it, unless that process started a session of its own, as a daemon does. There is nothing else to configure.

Commits start jobs. When the `post-commit` hook runs a pipeline, it also starts the due jobs that commit holds, so a script you haven't committed starts nothing (`fun-ci check` warns of one), while a project that keeps `.fun-ci/` out of git has the scripts in its folders as its jobs. A job is due when it has never run, when its last run was cancelled, or a day (daily) or a week (weekly) after its last run started, so a project nobody commits to runs none. A job runs once a period per repository: every checkout of it, an agent's worktree too, shares its runs, so a new worktree doesn't start every job again. The jobs take turns, spread evenly over the day: with four jobs, the first starts at once and each next one six hours later. `job_spacing: 30m` in `.fun-ci/config` sets the gap instead, and `0` starts them together. A job waiting its turn says when it starts. A job tests its branch's newest commit as it starts, so one that waited its turn tests the branch as it is then.

Only one run of a job happens at a time, in a worktree of its own. Jobs run at a lower priority than lint, the build and the fast suite, so they use only the cores those leave idle and never hold up a push. On macOS a job and the slow suite share one priority and slow each other down. It has 24 hours. A newer commit never cancels a job, and a job's result changes no run, no streak and no exit code. The [design](docs/design.md#daily-and-weekly-jobs) has the rest of the rules.

A failed job keeps its evidence as a failed stage does; add entries under `evidence: jobs: <name>:` in `.fun-ci/config` to keep more. `fun-ci check` lists the jobs it found, says which scripts it can't run, and warns of one no commit holds.

`fun-ci jobs` lists the jobs HEAD holds, each with how its last run went, on which commit (only the branch while one waits its turn), and when it is due again. `fun-ci why --job soak` prints everything kept about the job's last run, or why it didn't run (`--raw` for its whole output, `--json` for a document), and exits as `why` does for a stage. `fun-ci status` names the jobs whose last run tested the commit you ask about, and any job failing on another commit, and `fun-ci events` says when a job is scheduled, starts and finishes. `fun-ci cancel --job soak` stops the job's run, as `c` does in the console, so it runs again on the next commit. None of them changes a commit's verdict. A job's name is letters, digits, `.`, `_` and `-`, so those commands can be pasted as they are printed.

## Cleaning up

fun-ci removes its own leftovers, so its state folder doesn't grow with every run, and the worktrees and records of a repository you deleted don't stay for good. You can do it by hand too:

```bash
fun-ci prune --dry-run              # this project's worktrees and other entries, with sizes
fun-ci prune                        # remove them
fun-ci prune --leftovers --dry-run  # every leftover on the machine, with its size and its reason
fun-ci prune --leftovers            # remove them, printing each line as it goes
```

`fun-ci prune` works in a project. It removes the project's worktrees and fun-ci's other entries for it, caches included, and refuses while a run or a job holds one of their locks. `--leftovers` works from any directory and covers every project on the machine. A dry run changes nothing.

Once a day, a background run starts the same cleanup (`fun-ci prune --leftovers --daily`) after its lint, build and fast suite finish, so no commit waits for it. It starts no removal after its first minute and is stopped after five, and the rest waits for the next day. The first comes a day after fun-ci's state is set up, by an install or an upgrade. The last line of `fun-ci prune --leftovers --dry-run` reports the last one (`Last daily cleanup: 2026-12-14 09:12, removed 3.0M`, or `none yet`). When the last one kept an error or didn't finish, the next background run that finds a cleanup due says so in one line on stderr, at most once a day.

It takes only entries fun-ci made. It leaves alone an entry a run or a job holds, one used recently, anything of yours in the same folders, and a worktree a project still uses as a cache. A checkout or repository on a disk that may be away (under `/Volumes`, `/media`, `/run/media` or `/mnt`, or under an empty folder), or one fun-ci can't read, is never counted as gone.

History is trimmed too:

- A checkout keeps its newest 1,000 finished runs, and the newest run of each of the 20 branches the console shows. Older runs go a commit at a time, with their stages, and never while one of the commit's runs is unfinished.
- Evidence is kept for a project's newest 50 runs and raw output for its newest 10, trimmed as a run starts.
- `.fun-ci/console.log` keeps its newest half once it is over 1 MB.
- A daily or weekly job you deleted goes two weeks after its last run, with its worktree and its runs, once no checkout of the repository and no local branch has its script.

By hand, `fun-ci prune --leftovers` also gives the database file's free space back, once a quarter of the file is free and nothing runs. The daily cleanup never does, since that holds the database for its whole length.

## Watching: the console

```bash
fun-ci console
```

The console shows where each branch stands, one row per branch under its project's name: a mark for each stage (lint, the build, the fast suite and the slow suite, named in a legend at the top of the table), its outcome (`the fast suite failed after 1.4s`) and its time. The rows that need you come first, in one deep block; passed rows stay pale. It holds the twenty branches whose newest run changed last, so a failure on a branch nobody touches any more leaves it in time. Above them is a picture that shows the state of your runs without a word to read.

![The console's table on a busy board: a legend naming lint, the build, the fast suite and the slow suite over their columns of marks, three projects, a failed branch that conflicts with main in a deep red card, a timeout, a running branch and two pale passed ones](docs/screenshots/table.png)

While a run runs, a rocket flies. Each milestone a run passes has its own set of scenes, so you can tell which one it was from across the room, and a failure has its own.

| | |
|---|---|
| Lint passed: a teal sweep, a ripple or a spirit level | The build passed: amber blocks, gears or a ringing anvil |
| ![A teal line sweeping across the header](docs/screenshots/lint-sweep.png) | ![Two amber gears turning](docs/screenshots/build-gears.png) |
| The fast suite passed: a lightning strike, a very happy YAY or a jump to warp speed | The whole run passed: fireworks, a trophy, dancing leprechauns or a sunrise |
| ![YAY in rainbow letters with balloons](docs/screenshots/fast-yay.png) | ![The sun rising over hills](docs/screenshots/run-sunrise.png) |

Scenes queue and each plays to its end, so a failure never cuts a celebration short, and a run gets one explosion however many of its stages fail.

![The console after a run's fast suite failed: an explosion reading BOOM over the runs](docs/screenshots/failure.png)

When the scenes are done, the header rests on how the latest run went, so a glance a minute later still tells you: a calm tick after a pass, a pulsing hazard sign after a failure. The top right keeps count of the passes in a row.

| | |
|---|---|
| ![A tick over a calm teal horizon](docs/screenshots/rest-passed.png) | ![A pulsing hazard triangle](docs/screenshots/rest-failed.png) |

Five minutes after the latest run finished, the header goes quiet: a starry night, an aurora, fireflies, a fire in a medieval stone hearth while a storm rages at the window, a moonlit island with a lone palm, or snow falling on a pine forest, changing every five minutes while nothing runs. A small lamp in the corner stays green after a pass and flickers red after a failure.

| | |
|---|---|
| ![A fire in a stone hearth, with a green lamp in the corner](docs/screenshots/quiet-fireplace.png) | ![A moonlit island with a palm, with a red lamp in the corner](docs/screenshots/quiet-island.png) |

The daily and weekly jobs have a section of their own under the last project: each job's name, how often it runs, its mark, its last run's outcome with its branch and commit, and when it is due again (`passed on main 3a1f9c2 · due in 14h`), or that it runs on your next commit. When none of them failed or runs, the section folds into one pale line.

![The daily and weekly jobs under the table: soak failed a day ago on wip/foo, with a red stripe, mutation running for over an hour, with a blue one, deps-audit passed and due again in 14 hours, and lint-deep due on the next commit](docs/screenshots/jobs.png)

A branch that conflicts with the trunk says so on the line under its name, `conflicts with main`, and the header plays two strands braiding into a knot; when a later commit on the branch merges cleanly, the knot unties. A project whose trunk fun-ci last fetched over an hour ago, or couldn't fetch, says so beside its name.

Keys:

- `j` and `k`, or the arrow keys, move the cursor down and up
- `c` cancels the run under the cursor: one waiting to start at once, a running one once you answer `y` (`n` or `Esc` keeps it running); the footer offers it only while a run is running or waits to start. The cursor moves on past the last branch into the jobs, and `c` cancels a job too: one waiting its turn at once, a running one the same way; a cancelled job runs again on your next commit
- `h` hides the branch or job under the cursor, once you answer `s` (snooze) or `i` (ignore); `n` or `Esc` leaves it. `a` shows the hidden rows, and `h` on one of them brings it back (see [Hiding a branch or a job](#hiding-a-branch-or-a-job))
- `q` quits

The console is drawn in 24-bit colour when `COLORTERM` says the terminal has it (`truecolor` or `24bit`), and in 256 colours otherwise. The pictures above are the renderer's output replayed in a terminal emulator, set in Menlo; in your terminal the text is in your terminal's font.

The drawing is done by a separate program, `fun-ci-renderer`, written in Rust. The gem for Linux (x86_64, aarch64, musl) and macOS (arm64, x86_64) includes it; the x86_64 and aarch64 Linux builds need glibc 2.34 or newer. On other Unix-like systems you get the plain gem, where every command except `console` works; install the renderer with `cargo install fun-ci-renderer` (Rust 1.88 or newer), or point `FUN_CI_RENDERER` at a copy you built. Windows is not supported, because fun-ci forks its background pipeline, but WSL runs the Linux gem. When something goes wrong between the two, the details are in `.fun-ci/console.log`.

### Hiding a branch or a job

A branch you gave up on, or a job you already know is failing, can keep the top of the table red for days. Press `h` on its row and say how long it should stay out of view: `s` snoozes it until its next run, so it comes back when there is something new to see, and `i` ignores it until you bring it back. The footer counts the hidden rows. `a` shows them, pale, each saying how it was hidden, and `h` on one brings it back.

![Hiding rows in the console: h on spike/old-cache, a branch that failed three days ago, asks whether to snooze it until its next run or ignore it until shown again; ignored, it leaves the table. h on the failing soak job snoozes it. a then shows both again, pale: spike/old-cache ignored, soak snoozed until its next run](docs/screenshots/hiding.webp)

Hiding changes only your console's rows. The branch and the job still run, and `fun-ci jobs`, `status` and `why` report them as before, so an agent waiting on a commit sees everything.

## Asking: commands for agents and scripts

Every commit's output ends with the command that gets its verdict:

```
fun-ci: testing 3f9c2ab. Verdict: fun-ci wait 3f9c2ab --need all --follow-branch
```

The section `fun-ci init` writes into `AGENTS.md` tells an agent to run that command in the background after each commit. Agent harnesses wake the agent when a background command exits, so it hears about a failure without having to remember to ask. With `--follow-branch`, a newer commit on the branch cancels the older run, and the wait moves on to the newer run's verdict. A slow suite that started is never cancelled, and the newest commit's waiting one goes next, so that wait ends within about two slow suites' time, however fast the commits come.

`status` says where a commit's run stands and `wait` blocks until it is decided. Both exit with the verdict for the stages you need: `--need build` (lint and build), `fast` (the default) or `all` (the slow suite too).

| Exit code | Meaning |
|---|---|
| 0 | Passed |
| 1 | A needed stage failed |
| 2 | A needed stage ran over budget |
| 3 | Still undecided (`wait --within 30s` gives up at your deadline) |
| 4 | Superseded by a newer commit on the branch (`wait --follow-branch` moves on to it; a plain `wait` first runs the commit again, once) |
| 5 | No run for the commit |
| 6 | Passed, but conflicts with the trunk (only with `--trunk`) |
| 64 | Usage error |

A failed stage comes with its evidence. `status` and `wait` end with a digest and the command that shows the rest:

```
$ fun-ci status
fun-ci: 2330979 "Add shipping to the cart total" on main
  lint   passed         0.6s
  build  passed         0.3s
  fast   FAILED         0.3s
  slow   passed         0.5s (not needed for --need fast)
fast failed:
    1) Failure:
  CartTest#test_total_includes_shipping [test/cart_test.rb:16]:
  Expected: 104.95
    Actual: 99.95
fun-ci why 2330979 fast
```

`why` prints how the stage ended, each failure with its whole message and its own output, the extractors' excerpts of the output and the log files, and any problem collecting them. `why --raw` prints the whole output. Every command takes `--json`.

```
$ fun-ci why 2330979 fast
fun-ci: 2330979 "Add shipping to the cart total" on main
fast failed (exit 1) after 0.2s, budget 10s

Minitest's failures and errors (output:9-12), from section:minitest:
    1) Failure:
  CartTest#test_total_includes_shipping [test/cart_test.rb:16]:
  Expected: 104.95
    Actual: 99.95

The output's last lines, from output-tail:
  Run options: --seed 20502
  ...
  3 runs, 3 assertions, 1 failures, 0 errors, 0 skips
  rake aborted!
  Command failed with status (1)
  ...

The whole output: fun-ci why 2330979 fast --raw
```

`fun-ci runs` lists recent runs one line each, and `fun-ci events --follow` prints each run's events as JSON lines as they happen, for a supervising agent or a status bar. Each line has `at`, the time it happened, so the gap between two events can be read off the lines.

### Where your commit stands against the trunk

Each run also checks whether its commit would merge cleanly with your trunk: `trunk:` in `.fun-ci/config` if you name one, otherwise your remote's default branch. `status` and `wait` print its state, and for a conflict, the files and the fix:

```
$ fun-ci status
fun-ci: f473fdb "Add shipping to the cart total" on feat/cart
  lint   passed         0.2s
  build  passed         0.3s
  fast   passed         0.1s
  slow   passed         0.2s (not needed for --need fast)
  trunk  conflicts    origin/main 0e15acf, fetched just now, 1 ahead, 1 behind
    lib/cart.rb
Conflicts with origin/main in 1 file. When the task is done, integrate: git pull origin main (or git pull --rebase origin main if the branch isn't shared)
fun-ci why f473fdb trunk
```

A conflict is not a failure, so that run still exits 0. An agent that should integrate before calling its work done asks with `--trunk`, and gets 6 for a run that passed but conflicts; `fun-ci init` tells agents to. `fun-ci why f473fdb trunk` merges again and prints each conflicted region with the lines around it.

fun-ci fetches the trunk itself, at most every five minutes, into a ref of its own (`refs/fun-ci/trunk/...`), so your `origin/main` and `git status` are left as they were. The first fetch says so. `trunk_fetch: false` in `.fun-ci/config` stops it, `trunk_fetch: 30m` spaces it out, and `trunk: none` turns the check off. A trunk fetched over an hour ago, or whose last fetch failed, is marked STALE wherever it is shown.

### The evidence of a failed stage

With no configuration, fun-ci runs the presets for the tools your project has when a failure shows them. There are presets for the test runners of every stack `fun-ci init` knows, and for some compilers, linters and type checkers, such as rustc, gcc, go vet, tsc, RuboCop, ESLint, ruff, mypy and ShellCheck. Others read JSON logs from logstash-logback-encoder, ECS, pino and structlog. [docs/stacks.md](docs/stacks.md#presets) lists each one with the excerpts it takes and when it runs. Each preset is checked against the recorded output of a real failing run of its tool. `fun-ci check` lists the ones that apply to your project.

To keep more, add entries under `evidence:` in `.fun-ci/config`:

```yaml
evidence:
  stages:
    fast:
      - use: junit-files         # each failure in the JUnit XML the stage wrote,
        paths: [build/test-results/test/*.xml]   # as file, line, test and message
      - use: log-file            # the stage's own lines in it, and only those
        path: log/test.log
        grep: ["ERROR"]
        context: 5
    slow:
      - run: .fun-ci/evidence/problems   # your own extractor, in any language:
        format: json                     # the context on stdin, JSON on stdout
      - run: pkill -QUIT -g "$FUN_CI_PGID" java   # a thread dump before an overrun is killed
        on: overrun
```

Beside the entries, `evidence:` takes a few settings: `budget: 5` gives the extractors five seconds rather than two, `detect: false` stops fun-ci choosing presets by reading the output, `skip: [rspec]` leaves out the presets named, `mask:` adds patterns of your own to mask, and `masking: false` turns masking off.

`fun-ci extract fast --output saved.log` runs a stage's extractors against a saved output (`fun-ci why --raw > saved.log`), so you can try an entry without making a commit. A mistake under `evidence:` never stops a pipeline: `fun-ci check` reports it and `fun-ci why` names it.

Secrets in the stage's environment are masked before anything is kept: the value of any variable whose name holds TOKEN, SECRET, PASSWORD, PASSWD, API_KEY, PRIVATE_KEY or CREDENTIAL, and GitHub, AWS and Slack tokens, private keys and `Authorization:` headers wherever they appear. The state directory is readable by your user alone.

## Commands

```
fun-ci init                                     Scaffold .fun-ci/ for the detected project type
fun-ci init --everything                        init + install-hooks + check in one step
fun-ci init --stack NAME                        Scaffold .fun-ci/ for the stack named, such as go
fun-ci install-hooks                            Install post-commit and pre-push hooks
fun-ci install-hooks post-commit                Install a single hook type
fun-ci check                                    Verify .fun-ci/ setup
fun-ci console                                  Watch the runs
fun-ci status [commit] [--trunk]                Where a commit's run stands; the verdict is the exit code
fun-ci wait [commit] [--follow-branch]          Wait until that verdict is decided, then exit with it
fun-ci why [commit] [stage|trunk]               Everything kept about why a stage failed, or the conflict with the trunk
fun-ci runs                                     This project's recent runs, newest first
fun-ci jobs                                     This project's daily and weekly jobs and how each stands
fun-ci why --job <name>                         Everything kept about a job's latest run
fun-ci cancel --job <name>                      Stop a job's run; it runs again on the next commit
fun-ci events [--follow]                        The runs' events as JSON lines
fun-ci extract <stage> --output <file>          Try a stage's extractors on a saved output
fun-ci trigger <commit> <branch>                Run the whole pipeline in the foreground
fun-ci trigger --background <commit> <branch>   Start the pipeline in the background (the post-commit hook's command)
fun-ci prune [--dry-run]                        Remove fun-ci's worktrees and other entries for this project while no run or job is using them, or only list them
fun-ci prune --leftovers [--dry-run]            Remove fun-ci's leftovers on this machine, or only list them
fun-ci prune --leftovers --daily                The same, at most once a day (the command a background run starts)
```

`fun-ci --help` lists every option, and `fun-ci COMMAND --help` a command's own.

## Upgrading to 2.0

- Run `fun-ci install-hooks` again. The background pipeline now runs after the commit (`post-commit`), so it tests the commit you just made; the `pre-commit` hook tested the one before it. Until you do, each run tests the commit before yours, and `fun-ci check` warns you. Installing removes the `pre-commit` hook fun-ci 1.x wrote and leaves a hook of your own alone (`fun-ci check` warns if yours still calls fun-ci). The new `pre-push` hook waits for the verdict instead of running the pipeline again.
- The stages run in a worktree at the commit, not in your checkout. A script that relied on uncommitted files in your checkout won't see them any more.
- The database moved from `$TMPDIR` to `$XDG_STATE_HOME/fun-ci/`. Runs recorded by 1.x are not carried over.
- `fun-ci-trigger` and `fun-ci-tui` are gone; use `fun-ci trigger` and `fun-ci console`. `fun-ci trigger --no-validate` still works until 3.0, as the old name for `--background`.
- The console needs `fun-ci-renderer`, which the platform gems include (see [Watching: the console](#watching-the-console)).

The whole list is in [CHANGELOG.md](CHANGELOG.md).

## Development

```bash
bundle install
bundle exec rake   # the gate: tests, the renderer's tests, the binary contract, rubocop, clippy
```

How it is built is in [docs/architecture.md](docs/architecture.md), and the requirements are in [docs/acceptance-tests.md](docs/acceptance-tests.md). The renderer is written in Rust; install Rust with [rustup](https://rustup.rs), which picks up the version the repository pins in `rust-toolchain.toml`. `ruby script/readme_screenshots.rb` draws the pictures in this README again, on macOS, after `npm run --prefix script/screenshots/terminal setup` once.

## License

MIT
