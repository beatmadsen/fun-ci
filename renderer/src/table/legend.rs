//! The legend at the top of the table, above every project (design.md, The
//! console): each stage's name above its own column of marks, with a line
//! down from each name after it (`leaders` carries them on through the
//! table), and what the stage is for, so the marks mean something to someone
//! who has never seen fun-ci. When any description would run off the screen,
//! all are left out.


use super::STAGES;
use super::leaders;
use super::night::{LABEL, NOTE, ink};
use super::paint::{Paint, Part};
use crate::format::columns;
use crate::model::stage_name;

/// What each stage is for, in lint, build, fast, slow order.
pub const PURPOSES: [&str; 4] = [
    "checks the code without running it",
    "compiles the code and its tests",
    "quick tests, after lint and the build",
    "long tests, run in the background",
];

/// The legend on one line, for when the table has no room for the full one:
/// said above the footer, in the line the table leaves blank there.
pub const KEY: &str = "marks, left to right: lint · build · fast suite · slow suite";
/// The same, for a narrow screen.
pub const KEY_BRIEFLY: &str = "marks: lint · build · fast suite · slow suite";

/// The one-line legend that fits `width` columns from column `at`.
#[must_use]
pub fn key(width: u16, at: usize) -> &'static str {
    if at + columns(KEY) <= usize::from(width) { KEY } else { KEY_BRIEFLY }
}

/// Between a stage's name and what it is for.
const APART: &str = " · ";

/// Line `n` of the legend: a leader over each earlier stage's mark, then
/// stage `n`'s name over its own, and what it is for if the screen has room.
#[must_use]
pub fn legend(n: usize, paint: &Paint) -> Vec<Part> {
    let mut parts: Vec<Part> = (0..n).map(|i| (at(i, paint), "│".to_string(), ink(leaders::colour()))).collect();
    let name = stage_name(STAGES[n]).to_string();
    let after = at(n, paint) + columns(&name);
    parts.push((at(n, paint), name, ink(LABEL).bold()));
    parts.extend(described(paint).then(|| (after, format!("{APART}{}", PURPOSES[n]), ink(NOTE).italic())));
    parts
}

/// The column of stage `i`'s mark, where its name starts in the legend.
fn at(i: usize, paint: &Paint) -> usize {
    paint.columns.strip + 2 * i
}

/// Whether every stage's description fits on the screen beside its name.
fn described(paint: &Paint) -> bool {
    let end = |i: usize| at(i, paint) + columns(stage_name(STAGES[i])) + columns(APART) + columns(PURPOSES[i]);
    (0..STAGES.len()).all(|i| end(i) + paint.columns.margin <= usize::from(paint.frame.width))
}
