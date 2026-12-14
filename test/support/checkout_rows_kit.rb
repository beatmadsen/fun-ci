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
    @db.close
    FileUtils.rm_rf(@dir)
  end

  def raw = FunCi::Persistence::RawOutputs.beside(File.join(@dir, "db.sqlite3"))
  def raw_jobs = FunCi::Persistence::RawOutputs.for_jobs(File.join(@dir, "db.sqlite3"))

  # A run of the checkout with `stages` stage rows, each with raw output; answers the stage ids.
  def add_run(path, at: LONG_AGO, status: "completed", stages: 1)
    @db.execute("INSERT INTO pipeline_runs (commit_hash, branch, project_path, status, created_at, updated_at) " \
                "VALUES ('abc', 'main', ?, ?, ?, ?)", [path, status, stamp(at), stamp(at)])
    run_id = @db.last_insert_row_id
    Array.new(stages) { add_stage(run_id) }
  end

  def add_job_run(path, at: LONG_AGO, status: "completed")
    @db.execute("INSERT INTO job_runs (project_path, job, status, started_at, completed_at) " \
                "VALUES (?, 'nightly', ?, ?, ?)", [path, status, stamp(at), stamp(at)])
    @db.last_insert_row_id.tap { |id| raw_jobs.write(id, "job output") }
  end

  def add_trunk_check(path, at: LONG_AGO, trunk_sha: rand(10**9).to_s)
    @db.execute("INSERT INTO trunk_checks (project_path, commit_hash, trunk_sha, checked_at) VALUES (?, 'abc', ?, ?)",
                [path, trunk_sha, stamp(at)])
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
