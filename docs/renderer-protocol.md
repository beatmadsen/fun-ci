# Renderer protocol, version 1

The reference for the messages between the `fun-ci` gem and
`fun-ci-renderer`: what each side sends, and what each field means.

Transport: JSON Lines. One JSON object per line, UTF-8, `\n`-terminated.
Every message has a `"t"` (type). Unknown fields are ignored; unknown types are
answered with an `error` message and otherwise ignored (forward compatibility).

- Ruby → renderer: the renderer's **stdin**.
- Renderer → Ruby: the renderer's **stdout**.
- The renderer draws on `/dev/tty` (or, headless, into its frame recorder).
- The renderer's stderr is for diagnostics only; Ruby logs it, never parses it.

## Lifecycle

```
Ruby                                  renderer
 | spawn fun-ci-renderer               |
 | -- hello {v:1} -------------------> |
 | <------------- ready {v:1,cols,rows}|   (raw mode + alt screen entered)
 | -- board {...} -------------------> |   (renders immediately)
 | <-------------------- key {key:"j"} |
 | -- board {...} -------------------> |
 | <---------- resize {cols:120,rows:40}
 | -- board {...} (new page size) ---> |
 | -- event {name:"stage_failed"} ---> |   (plays an animation)
 | -- quit --------------------------> |
 |                                     |   (restores terminal, exits 0)
```

- EOF on stdin is treated as `quit`. The terminal is always restored: on EOF,
  `quit`, a panic, and SIGTERM, SIGHUP or SIGINT (which then exit with
  `128 + signal`, so 143 for SIGTERM).
- The renderer draws on `/dev/tty`; `--tty <path>` names another terminal
  device (tests use a pseudo-terminal this way).
- If `hello.v` isn't supported, the renderer replies `error{code:"version"}`,
  restores the terminal and exits 2.
- Ruby sends `board` whenever its data changes and at least every 5 s. The
  renderer redraws on its own clock using the latest `board`: 10 fps while
  anything animates or runs, otherwise as often as the header's scene asks
  (the idle night sky, 4 fps; a scene that keeps still, once a second).
  "Animates" means an event's animation (in the header or over a stage) is
  playing or queued; the looping idle and running scenes do not count by
  themselves. The next frame is due that interval after the last one drawn.
- The header is a scene painted afresh for each frame over the terminal's
  full width, as it is at the time since it started on a clock that only
  moves forward (wall time live, the sum of ticks headless), so it moves at
  the same speed whatever the draw rate. Each cell is drawn as the quadrant
  or lower-block glyph, or up to three braille dots, and the two colours that
  come closest to the 4x8 pixels it covers. Only the header cells that
  changed since the last frame are drawn again.
- The renderer draws the header in 24-bit colour when `COLORTERM` is
  `truecolor` or `24bit`, otherwise in the nearest of xterm's 256 colours;
  `--colours 24bit|256` overrides that.
- Nothing is drawn before the first `board`. Each `board` is drawn at once,
  and its `now` sets the renderer's clock, which then advances with wall
  time until the next `board`.
- A live frame is byte for byte the headless frame for the same state and
  clock: both draw through the same code.

## Ruby → renderer

### `hello`
`{"t":"hello","v":1}`

### `board`
The full state to show. Always complete — never a diff.

```json
{"t":"board",
 "now": 1790000000,
 "streak": 7,
 "cursor": 0,
 "confirming": false,
 "has_more": true,
 "runs": [
   {"id": 42, "sha": "a3f7c01e...", "branch": "main",
    "project": "/home/erik/src/fun-ci",
    "status": "running", "started_at": 1789999880, "updated_at": 1789999990,
    "stages": [
      {"stage": "lint",  "status": "passed",  "duration_ms": 300},
      {"stage": "build", "status": "passed",  "duration_ms": 200},
      {"stage": "fast",  "status": "running", "started_at": 1789999990},
      {"stage": "slow",  "status": "pending"}
    ]}
 ]}
```

- `now` lets headless/test runs pin the clock; live runs send wall time and the
  renderer advances from there.
- `status` values (run): `pending`, `running`, `passed`, `failed`, `timeout`,
  `cancelled`. (stage): `pending`, `running`, `passed`, `failed`, `cancelled`,
  `timeout`.
- `sha` is always the full 40-hex SHA; shortening is the renderer's job.
- `duration_ms` (a finished stage) is a whole number of milliseconds, never
  negative. A board with a field the renderer cannot read is dropped whole, and
  the renderer reports the parse error, so one bad field keeps the screen from
  changing.
- `updated_at` is the run's last status change; the row's age (`2m`) counts
  from it.
- `project` (optional) is the path of the project the run belongs to. When the
  page holds rows of more than one project, the renderer puts each project's
  rows under its basename.
- `trunk` (optional) on a run is its branch's standing against the trunk,
  `{"branch_state": "conflicts", "trunk": "main"}`. Ruby sends it when the
  branch's latest settled check conflicts. The renderer says
  `conflicts with <trunk>` on the line under the branch.
- `folded` (optional) on a run says how many cancelled runs of its branch,
  one after another, it stands for, itself included (a rebase leaves such a
  stream). The renderer says `<folded> runs cancelled` and draws no marks.
  Ruby leaves it out for a run that stands for itself alone.
- `stale_trunks` (optional) names the projects whose trunk is stale,
  `[{"project": "/src/app", "since": 1789989200}]`, `since` being the last
  good fetch (epoch seconds) or null when the last fetch failed. The renderer
  says so beside the project's name, or on a line above the footer when the
  screen is too short for names. Ruby leaves it out when no trunk is stale.
- `jobs` (optional) is the section of daily and weekly jobs below the table
  (`design.md`, Daily and weekly jobs), one per job of the projects on the
  board, in the order shown:
  `{"project": "/src/app", "name": "soak", "cadence": "weekly",
  "status": "failed", "run_id": 9, "sha": "9e0b1d4...", "branch": "wip/foo",
  "started_at": 1789988000, "updated_at": 1789999520, "due_at": 1790592800}`.
  `cadence` is `daily` or `weekly`. `status` is `due` (the job never ran, or
  its latest run was cancelled), `scheduled` (a commit started it and it waits
  its turn, until `starts_at`), `running`, `passed`, `failed`, `timeout`, or
  `lost` (its process died before it said how the run ended). A `scheduled`
  job carries `starts_at`, when its turn comes (epoch seconds), in place of
  `started_at` and `updated_at`, since its run has not begun:
  `{"project": "/src/app", "name": "asan", "cadence": "daily",
  "status": "scheduled", "run_id": 10, "branch": "main",
  "starts_at": 1790000600}`. It carries no `sha` either: the commit it runs is
  the branch's head when its turn comes, so the renderer names the branch alone.
  A renderer older than 2.3.0 shows it in a state it doesn't know.
  The run's fields are those of the job's latest run, and are left out for a
  job that never ran; `updated_at` is when it ended, or started while it
  runs. `due_at` is when the job is due again, left out while it is due now
  or runs. Ruby leaves `jobs` out when there are none. `cursor` goes on past
  the last run into the jobs: `cursor` equal to `runs`' length is the first
  job. `runs` is then two shorter than a page, leaving the job section its
  blank line and one line.
- `hidden_rows` (optional) is how many branches and jobs the user hid in the
  console (`design.md`, The console), whether `runs` and `jobs` hold them or
  not. Ruby leaves it out when none is hidden. `runs` and `jobs` hold only
  the rows in view, until the user asks to see the hidden ones (`a`): then a
  hidden branch's run is in its place in `runs` and a hidden job last in
  `jobs`, each with `hidden`, `snoozed` (until its next run) or `ignored`.
  The renderer draws such a row pale, without a stripe, saying how it was
  hidden in place of what happened, and counts none of them as needing you.
  A way of hiding it doesn't know, it calls `hidden`.
- `hiding` (optional) is true while the footer asks how to hide the branch or
  job under the cursor, as `confirming` is while it asks whether to cancel. The
  renderer then shows `Hide <name>?` and the keys that answer, `s`, `i` and
  `n`. Ruby leaves it out otherwise. A renderer older than 2.5.0 ignores
  these three fields, so its footer neither asks nor says that rows are
  hidden.
- `runs` holds one run per branch, the branch's newest, in the order the rows
  are shown, which is the order the cursor moves in: a project's branches
  together, the project that most needs you first, and within a project a
  failure, then a timeout or a conflict, running, scheduled, passed and
  cancelled, newest first among equals. The renderer draws them in that order
  and starts a project's label wherever the project changes.
- `runs` is one page: at most `rows - 18` rows for the terminal's `rows`, the
  branches whose newest run most needs you (by its status) and then the most
  recently run,
  scrolled so the row under the cursor is on it; that many fit one line each
  under the 14-row header with room for the footer, and the renderer folds and
  closes up what it must to show them, keeping the cursor's row on screen.
  `cursor` indexes into `runs`, and `has_more` says there are rows below the
  page. Ruby pages from the `rows` of `ready` and of each `resize`.

### `event`
`{"t":"event","name":"<name>","run_id":42,"stage":"fast"}`

Two kinds, both with `run_id`. The renderer chooses the animation.

- A stage changed: `stage_passed`, `stage_failed` (failed or timed out), with
  `stage`. They drive the effects on that stage's column.
- A run reached a milestone: `lint_passed`, `build_passed`, `fast_passed`,
  `run_passed`, `run_failed`, without `stage`. They drive the header. Ruby
  sends one per milestone, in the order the run reached them (lint and build in
  the order their stages finished), none once the run has failed, and none for a cancelled
  run (`design.md`, A run's states).

- A branch started or stopped conflicting with the trunk: `trunk_conflict`,
  `trunk_clear`, with `run_id` (one such branch's newest run) and `branches`
  (how many changed). Ruby sends at most one of each a poll, keyed on project
  and branch, and none when a check couldn't be made. They play a scene from
  their own pools and, for a conflict, a footer banner; neither changes the
  resting outcome, the lamp or the streak.

Stage events come before milestone events, and milestone events before trunk
events, when they happened since the last `board`.

### `quit`
`{"t":"quit"}`

## Renderer → Ruby

### `ready`
`{"t":"ready","v":1,"cols":120,"rows":40}`

### `key`
`{"t":"key","key":"j"}` — `key` is a single printable character, or one of
`up`, `down`, `enter`, `esc`, `ctrl_c`. Ruby's `KeyHandler` gives it meaning.
`ctrl_c` is delivered as a key (raw mode), and Ruby answers with `quit`.

How terminal bytes become keys: a printable character (any UTF-8 character
that is not a control character) is itself; `ESC [ A` and `ESC O A` are `up`,
`ESC [ B` and `ESC O B` are `down`; CR or LF is `enter`; byte 3 is `ctrl_c`; an
escape byte that starts no sequence is `esc`. Other control bytes and escape
sequences send nothing. Each read from the terminal is decoded on its own,
since a terminal writes a sequence in one go; several keys in one read are
sent in order, one message each.

### `resize`
`{"t":"resize","cols":120,"rows":40}` — Ruby recomputes the page size and sends
a fresh `board`.

Sent when the terminal's size changes and differs from the size last reported
(in `ready` or an earlier `resize`). Once the first `board` has arrived, the
renderer redraws at the new size at once, with the board it has, rather than
leave the old layout on screen until Ruby's fresh `board`.

The renderer hears of a size change through SIGWINCH, which the kernel sends
to the foreground process group of a terminal's session. `/dev/tty` is always
the renderer's controlling terminal; a device named with `--tty` is one only
if the renderer's session has made it so, and otherwise no `resize` is sent.

### `error`
`{"t":"error","code":"parse"|"unknown_type"|"version"|"terminal","detail":"..."}`

`terminal` means the renderer could not open `/dev/tty` or enter raw mode;
it exits 1 after sending it.

## Headless mode

`fun-ci-renderer --headless --cols 80 --rows 24 --scenario <file> --out <dir>`

Reads messages from the scenario file instead of stdin (with `{"t":"tick","ms":100}`
lines advancing the fake clock) and writes, per frame:

- `frames.jsonl`: cell grid per frame (text, fg, bg, attrs), for machine checks
- `frames/NNNN.png`: each frame rendered with a bundled monospace font, for
  visual review of layout and motion
- `sheet.png`: contact sheet of all frames
- `frames.cast`: asciicast v2, for human playback
- `stats.json`: per frame, bytes written, longest row, cells changed since the
  previous frame, luminance histogram, dark-cell share and hue spread; per
  animation, frame count

`tick` is only valid in headless mode. `--cols`/`--rows` are the terminal size
until the scenario's first `resize`. An unreadable scenario or output
directory exits 64 with the reason on stderr.

The details, which `renderer/tests/suite/headless.rs` and `headless_measures.rs` pin:

- Each frame is what the terminal shows after feeding every frame so far to one
  `vt100` emulator. `frames.jsonl` has one object per frame:
  `{"frame":N,"cols":C,"rows":R,"cells":[[{"text","fg","bg","attrs"}...]...]}`,
  with colours `"default"`, `{"idx":N}` or `{"rgb":[r,g,b]}` and attrs a list
  of `bold`, `dim`, `italic`, `underline`, `inverse`.
- PNG cells are 8x16 pixels: the MIT-licensed `font8x8` bitmap font compiled
  into the binary, each row doubled, block and quadrant glyphs included;
  braille (the spinner, and fine points of light in the header) is drawn as dots.
  Headless frames are in 24-bit colour unless `--colours 256` is given.
  Colours are the xterm 256-colour palette, default foreground `#e5e5e5` on
  black; bold brightens colours 0-7 to 8-15, dim takes the foreground to 5/8.
- `sheet.png` tiles every frame at half size, `ceil(sqrt(n))` across.
- `frames.cast` starts at the first frame's size, has an `"o"` event per frame
  at its scenario time and an `"r"` event before a frame drawn at a new size.
- `stats.json` is `{"frames":[...],"animations":{"<name>":frames}}`. Per frame:
  `bytes`; `longest_row` (columns up to the last glyph of the longest row);
  `cells_changed` (cells that differ from the previous frame, or non-blank
  cells for the first frame and after a resize); `luminance_histogram` (pixel
  counts in eight buckets of 32 luminance levels, Rec. 709 weights);
  `dark_cell_share` (share of cells whose visible colour, the foreground of a
  glyph or else the background, has luminance under 64); `hue_spread` (how
  many 30-degree hue sectors the glyphs' colours cover, greys and near-black
  excluded). `animations` counts the frames each header animation was shown.

### Scenario files

`contract/scenarios/<name>.jsonl` are the scenarios the renderer replays with
`--headless --scenario` (AT-3.3, AT-3.4), and that its snapshot tests draw.

- Every scenario starts with `{"t":"resize","cols":C,"rows":R}`. In a scenario,
  `resize` means *the terminal changed size*; it takes effect at the next frame.
- `board` replaces the state and sets the clock to its `now`. It doesn't draw.
- `event` is sent alongside the `board` that caused it. It may carry
  `"animation":"<name>"` (e.g. `"success"`, `"explosion"`) to pin a choice the
  renderer would otherwise make at random. Live Ruby never sends that field.
- `{"t":"tick","ms":100}` advances the clock and draws **exactly one frame**.
  Frames are numbered from 1 in tick order, so each snapshot frame names one
  moment.

What the renderer draws for each scenario is held as a snapshot, frame by frame,
in `renderer/tests/suite/snapshots/` (`snapshots.rs`): each frame's header
rows as one digest of their cells (the header is a picture, reviewed as the
headless PNGs), then the rows below it as characters, then a letter per cell
for its style, with a legend. Each scene also has a gallery snapshot
(`scenes.rs`): digests of its cells at fixed moments.

## Contract fixtures

`contract/fixtures/*.jsonl` hold canonical conversations. The Ruby suite
asserts that `ConsoleSession` emits exactly the Ruby→renderer lines given the
recorded renderer→Ruby lines; the Rust suite asserts the reverse. Changing the
protocol means changing a fixture, which breaks both suites until both sides
agree.

Each line is an object with exactly one key:

- `{"ruby": <message>}`: a line Ruby sends the renderer.
- `{"renderer": <message>}`: a line the renderer sends Ruby.
- `{"state": {"now": <epoch>, "runs": [...]}}`: Ruby-side context the renderer
  never sees: what the database holds (runs as `BoardData` reads them from
  SQLite) and the clock. A state also carries `jobs` and `stale_trunks` when
  the poll finds any. The first `state` line is the starting point; each later
  one is what Ruby's next poll finds.

The Ruby replay (`test/acceptance/test_contract_fixtures.rb`) feeds in the
`renderer` lines and compares the whole conversation, both directions in
order, with the fixture.
The Rust side (`renderer/tests/suite/contract_fixtures.rs`) feeds a live
session the `ruby` lines, and the keys and sizes that make the renderer write
its lines (a `key` becomes the bytes a terminal sends for it, `ready` sets the
terminal's size), and compares what it writes with the `renderer` lines. A
new fixture has to be named there too, or that suite fails.
