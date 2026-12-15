# frozen_string_literal: true

require "fun_ci/persistence/database"
require "fun_ci/persistence/raw_outputs"
require "tmpdir"

# A database in a temp folder holding rows of checkouts, with raw output files
# beside it, for the tests of what fun-ci keeps of a checkout that is gone.
module CheckoutRowsKit
  NOW = Time.utc(2026, 12, 14, 12, 0, 0)
  LONG_AGO = NOW - (30 * 86_400)
  YESTERDAY = NOW - 86_400
  GONE = "/nowhere/gone-checkout"
  OTHER = "/nowhere/other-checkout"

  def open_database
    @dir = Dir.mktmpdir("state")
    @db = FunCi::Persistence::Database.connection(File.join(@dir, "db.sqlite3"))
    FunCi::Persistence::Database.migrate!(@db)
  end

  def close_database
    @linked&.close
    @db.close
    FileUtils.rm_rf(@dir)
  end

  # A connection to the database through a link to its folder, as a state
  # folder under a link (macOS's /var) is reached; answers the link and the connection.
  def open_through_a_link
    link = File.join(Dir.mktmpdir("link"), "state")
    File.symlink(@dir, link)
    @linked = FunCi::Persistence::Database.connection(File.join(link, "db.sqlite3"))
    [link, @linked]
  end

  def raw = FunCi::Persistence::RawOutputs.beside(File.join(@dir, "db.sqlite3"))
  def raw_jobs = FunCi::Persistence::RawOutputs.for_jobs(File.join(@dir, "db.sqlite3"))

  # A run of the checkout with `stages` stage rows, each with raw output; answers the stage ids.
  # Options: at, status, stages, branch, commit.
  def add_run(path, **options)
    run = { at: LONG_AGO, status: "completed", stages: 1, branch: "main", commit: "abc" }.merge(options)
    @db.execute("INSERT INTO pipeline_runs (commit_hash, branch, project_path, status, created_at, updated_at) " \
                "VALUES (?, ?, ?, ?, ?, ?)",
                [run[:commit], run[:branch], path, run[:status], stamp(run[:at]), stamp(run[:at])])
    run_id = @db.last_insert_row_id
    Array.new(run[:stages]) { add_stage(run_id) }
  end

  def run_ids(path) = @db.execute("SELECT id FROM pipeline_runs WHERE project_path = ? ORDER BY id", [path]).flatten

  def add_job_run(path, at: LONG_AGO, status: "completed")
    @db.execute("INSERT INTO job_runs (project_path, job, status, started_at, completed_at) " \
                "VALUES (?, 'nightly', ?, ?, ?)", [path, status, stamp(at), stamp(at)])
    @db.last_insert_row_id.tap { |id| raw_jobs.write(id, "job output") }
  end

  def add_trunk_check(path, at: LONG_AGO, commit: "abc", trunk_sha: rand(10**9).to_s)
    @db.execute("INSERT INTO trunk_checks (project_path, commit_hash, trunk_sha, checked_at) VALUES (?, ?, ?, ?)",
                [path, commit, trunk_sha, stamp(at)])
  end

  def add_hidden_branch(path, branch)
    @db.execute("INSERT INTO hidden_branches (project_path, branch, kind, hidden_at) VALUES (?, ?, 'ignored', ?)",
                [path, branch, stamp(LONG_AGO)])
  end

  def add_trunk_fetch(path) = @db.execute("INSERT INTO trunk_fetches (project_path, failures) VALUES (?, 0)", [path])

  def add_hidden_rows(path)
    @db.execute("INSERT INTO hidden_branches (project_path, branch, kind, hidden_at) VALUES (?, 'x', 'ignored', ?)",
                [path, stamp(LONG_AGO)])
    @db.execute("INSERT INTO hidden_jobs (project_path, job, kind, hidden_at) VALUES (?, 'nightly', 'ignored', ?)",
                [path, stamp(LONG_AGO)])
  end

  # One of each, and two stages for the run.
  def every_kind_of_row(path)
    add_run(path, stages: 2)
    add_job_run(path)
    add_trunk_check(path)
    add_trunk_fetch(path)
    add_hidden_rows(path)
  end

  def add_orphans_of_a_gone_commit(trunk_checks: 3, hidden_branches: 2)
    trunk_checks.times { add_trunk_check(GONE, commit: "c0") }
    hidden_branches.times { |index| add_hidden_branch(GONE, "gone-#{index}") }
  end

  def add_runs_of_twenty_recent_branches
    20.times { |index| add_run(OTHER, branch: "recent-#{index}", at: YESTERDAY) }
  end

  def row_count(table, path = nil)
    return @db.get_first_value("SELECT COUNT(*) FROM #{table}") unless path

    @db.get_first_value("SELECT COUNT(*) FROM #{table} WHERE project_path = ?", [path])
  end

  private

  def add_stage(run_id)
    @db.execute("INSERT INTO stage_jobs (pipeline_run_id, stage, status) VALUES (?, 'fast', 'failed')", [run_id])
    @db.last_insert_row_id.tap { |id| raw.write(id, "stage output") }
  end

  def stamp(time) = time.utc.iso8601
end
