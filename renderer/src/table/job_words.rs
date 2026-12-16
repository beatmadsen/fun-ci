//! What a daily or weekly job's row says (design.md, Daily and weekly jobs):
//! `failed after 3h12m on wip/foo 9e0b1d4 · due in 3d`, `running on main
//! 3a1f9c2 · 1h12m`, `stopped without a result on main 3a1f9c2 · due in 3d`
//! (its process died before it said how the run ended), `passed on main 3a1f9c2 · due in 14h`, `due · runs on
//! your next commit`. On a narrow screen the same, briefly: `failed · 3h12m`,
//! `passed · due in 14h`, `due · next commit`. One waiting its turn to start:
//! `starts in 8m on main 3a1f9c2`, briefly `starts in 8m`.

use super::hiding;
use crate::format::{seconds_since, short_sha};
use crate::model::{Job, JobStatus};

/// What a job says whose state this fun-ci doesn't know.
const UNKNOWN: &str = "in a state this fun-ci doesn't know";

/// What `job` says, at the clock `now_ms`: how it was hidden, for a hidden job.
#[must_use]
pub fn said(job: &Job, now_ms: i64) -> String {
    job.hidden.map_or_else(|| happened(job, now_ms), |how| hiding::said(how, false).to_string())
}

fn happened(job: &Job, now_ms: i64) -> String {
    match job.status {
        JobStatus::Due => "due · runs on your next commit".to_string(),
        JobStatus::Scheduled => format!("{} on {}", starts(job, now_ms), commit(job)),
        JobStatus::Lost => format!("stopped without a result on {} · {}", commit(job), due(job, now_ms)),
        JobStatus::Running => format!("running on {} · {}", commit(job), span(seconds_since(job.started_at.unwrap_or(0), now_ms))),
        JobStatus::Passed => format!("passed on {} · {}", commit(job), due(job, now_ms)),
        JobStatus::Failed => format!("failed after {} on {} · {}", span(ran_for(job)), commit(job), due(job, now_ms)),
        JobStatus::Timeout => format!("ran out of time after {} on {} · {}", span(ran_for(job)), commit(job), due(job, now_ms)),
        JobStatus::Unknown => UNKNOWN.to_string(),
    }
}

/// What `job` says, briefly, for a narrow screen.
#[must_use]
pub fn said_briefly(job: &Job, now_ms: i64) -> String {
    job.hidden.map_or_else(|| happened_briefly(job, now_ms), |how| hiding::said(how, true).to_string())
}

fn happened_briefly(job: &Job, now_ms: i64) -> String {
    match job.status {
        JobStatus::Due => "due · next commit".to_string(),
        JobStatus::Scheduled => starts(job, now_ms),
        JobStatus::Lost => "stopped · no result".to_string(),
        JobStatus::Running => format!("running · {}", span(seconds_since(job.started_at.unwrap_or(0), now_ms))),
        JobStatus::Passed => format!("passed · {}", due(job, now_ms)),
        JobStatus::Failed => format!("failed · {}", span(ran_for(job))),
        JobStatus::Timeout => format!("timed out · {}", span(ran_for(job))),
        JobStatus::Unknown => "state unknown".to_string(),
    }
}

/// `starts in 8m`, or `starts now` once its turn has come.
fn starts(job: &Job, now_ms: i64) -> String {
    match job.starts_at.map(|at| -seconds_since(at, now_ms)) {
        Some(left) if left > 0 => format!("starts in {}", roughly(left)),
        _ => "starts now".to_string(),
    }
}

/// `wip/foo 9e0b1d4`: the branch and commit the run tested; the branch alone
/// for a job waiting its turn, which has no commit yet.
fn commit(job: &Job) -> String {
    let branch = job.branch.as_deref().unwrap_or_default();
    job.sha.as_deref().map_or_else(|| branch.to_string(), |sha| format!("{branch} {}", short_sha(sha)))
}

/// How long the latest run ran, in seconds.
fn ran_for(job: &Job) -> i64 {
    job.updated_at.unwrap_or(0) - job.started_at.unwrap_or(0)
}

/// `due in 14h`, or `due` when it is due now.
fn due(job: &Job, now_ms: i64) -> String {
    due_in(job, now_ms).map_or_else(|| "due".to_string(), |when| format!("due in {when}"))
}

/// How long until `job` is due again, `14h`, or none while it is due now or runs.
#[must_use]
pub fn due_in(job: &Job, now_ms: i64) -> Option<String> {
    job.due_at.map(|at| roughly(-seconds_since(at, now_ms)))
}

/// A run's length: `42s`, `50m`, `3h12m`, `1d`, `1d2h`.
#[must_use]
pub fn span(seconds: i64) -> String {
    let (days, hours, minutes) = (seconds / 86_400, seconds % 86_400 / 3600, seconds % 3600 / 60);
    match seconds {
        ..60 => format!("{}s", seconds.max(0)),
        60..3600 => format!("{minutes}m"),
        3600..86_400 if minutes == 0 => format!("{hours}h"),
        3600..86_400 => format!("{hours}h{minutes:02}m"),
        _ if hours == 0 => format!("{days}d"),
        _ => format!("{days}d{hours}h"),
    }
}

/// How long until something, rounded up, since it is still to come, in the
/// largest unit it reaches once rounded: `45m`, `14h`, `3d`.
fn roughly(seconds: i64) -> String {
    let up = |unit: i64| (seconds + unit - 1) / unit;
    let (minutes, hours) = (up(60).max(1), up(3600));
    if minutes < 60 {
        format!("{minutes}m")
    } else if hours < 24 {
        format!("{hours}h")
    } else {
        format!("{}d", up(86_400))
    }
}
