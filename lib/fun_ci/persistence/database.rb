# frozen_string_literal: true

require "sqlite3"
require_relative "stage_job"
require_relative "hidden_row_tables"
require_relative "leftover_sweeps"

module FunCi
  module Persistence
    module Database
      PIPELINE_RUNS_TABLE = <<~SQL
        CREATE TABLE IF NOT EXISTS pipeline_runs (
          id INTEGER PRIMARY KEY,
          commit_hash TEXT,
          branch TEXT,
          status TEXT DEFAULT 'scheduled',
          pid INTEGER,
          created_at TEXT,
          updated_at TEXT
        )
      SQL

      STAGE_JOBS_TABLE = <<~SQL
        CREATE TABLE IF NOT EXISTS stage_jobs (
          id INTEGER PRIMARY KEY,
          pipeline_run_id INTEGER REFERENCES pipeline_runs(id),
          stage TEXT,
          status TEXT DEFAULT 'scheduled',
          started_at TEXT,
          completed_at TEXT
        )
      SQL

      # One row per commit and trunk SHA, written once, of which a commit keeps its latest
      # (architecture.md, Checking against the trunk).
      TRUNK_CHECKS_TABLE = <<~SQL
        CREATE TABLE IF NOT EXISTS trunk_checks (
          id INTEGER PRIMARY KEY,
          project_path TEXT, commit_hash TEXT, trunk_remote TEXT, trunk_branch TEXT, trunk_sha TEXT,
          trunk_seen_at TEXT, checked_at TEXT,
          outcome TEXT, ahead INTEGER, behind INTEGER, files TEXT, reason TEXT,
          UNIQUE (project_path, commit_hash, trunk_sha)
        )
      SQL

      # When fun-ci last fetched each project's trunk (architecture.md, Checking against the trunk).
      TRUNK_FETCHES_TABLE = <<~SQL
        CREATE TABLE IF NOT EXISTS trunk_fetches (
          project_path TEXT PRIMARY KEY, claimed_at INTEGER, fetched_at TEXT, failures INTEGER, error TEXT
        )
      SQL

      # Each run of a project's daily and weekly jobs (architecture.md, Daily and weekly jobs).
      JOB_RUNS_TABLE = <<~SQL
        CREATE TABLE IF NOT EXISTS job_runs (
          id INTEGER PRIMARY KEY,
          project_path TEXT, job TEXT, cadence TEXT, commit_hash TEXT, branch TEXT,
          status TEXT, started_at TEXT, completed_at TEXT, lock_file TEXT, pid INTEGER, group_pid INTEGER,
          exit_status INTEGER, signal TEXT, output_tail TEXT, evidence TEXT, budget INTEGER
        )
      SQL

      # Opening and migrating hold an exclusive lock on a file beside the
      # database, so fun-ci processes starting at once set it up one at a time.
      # SQLite's busy timeout doesn't cover the switch to WAL, and a column can
      # appear between one process's check and its ALTER.
      def self.connection(db_path, open: SQLite3::Database.method(:new))
        with_setup_lock(db_path) { configure(open.call(db_path)) }
      end

      # Columns added after the tables were first released, so older
      # databases gain them on the next migrate!.
      ADDED_COLUMNS = [%w[pipeline_runs pid INTEGER], %w[pipeline_runs project_path TEXT],
                       %w[pipeline_runs trigger_pid INTEGER], %w[pipeline_runs slot_lock TEXT],
                       %w[stage_jobs pid INTEGER], %w[stage_jobs finished_order INTEGER],
                       %w[stage_jobs output_tail TEXT], %w[stage_jobs failures TEXT],
                       %w[pipeline_runs waited_at TEXT], %w[stage_jobs exit_status INTEGER],
                       %w[stage_jobs signal TEXT], %w[stage_jobs budget INTEGER], %w[stage_jobs pruned INTEGER],
                       %w[stage_jobs evidence TEXT], %w[pipeline_runs fetch_pgid INTEGER],
                       %w[pipeline_runs trunk_started_at TEXT], %w[job_runs budget INTEGER],
                       %w[job_runs claimed_at TEXT], %w[job_runs began_at TEXT],
                       %w[job_runs repository TEXT], %w[pipeline_runs slot_order INTEGER]].freeze

      TABLES = [PIPELINE_RUNS_TABLE, STAGE_JOBS_TABLE, TRUNK_CHECKS_TABLE, TRUNK_FETCHES_TABLE, JOB_RUNS_TABLE,
                *HiddenRowTables::ALL, LeftoverSweeps::TABLE].freeze

      # Where a commit arrived on its branch, which the board and the canceller
      # look up for every run they read (Persistence::Arrival); runs are never
      # deleted, so without it each lookup scans them all.
      ARRIVAL_INDEX = "CREATE INDEX IF NOT EXISTS pipeline_runs_arrival " \
                      "ON pipeline_runs (project_path, branch, commit_hash)"

      def self.migrate!(db)
        with_setup_lock(db.filename("main")) do
          TABLES.each { |table| db.execute(table) }
          ADDED_COLUMNS.each { |table, column, type| add_column_if_missing(db, table, column, type) }
          AFTER_TABLES.each { |statement| db.execute(statement) }
          number_failures_kept_unnumbered(db)
        end
      end

      # Runs started on a detached HEAD before 2.0.1 were kept with no branch name.
      NAME_DETACHED = "UPDATE pipeline_runs SET branch = 'detached' WHERE branch = ''"

      # Run in this order once the tables have their columns.
      AFTER_TABLES = [ARRIVAL_INDEX, NAME_DETACHED, LeftoverSweeps::SEED].freeze

      # In 2.4.0 and earlier, a slow stage whose process died was kept failed
      # with no finish order, which a verdict needs to tell which failure came
      # first.
      FAILURES_KEPT_UNNUMBERED = "SELECT id FROM stage_jobs WHERE finished_order IS NULL " \
                                 "AND status IN ('failed', 'timed_out') ORDER BY completed_at, id"

      # Numbers each after the rest of its run, in the order they ended.
      def self.number_failures_kept_unnumbered(db)
        db.execute(FAILURES_KEPT_UNNUMBERED).each do |(id)|
          db.execute("UPDATE stage_jobs SET finished_order = #{StageJob::NEXT_IN_RUN} WHERE id = ?", [id])
        end
      end
      private_class_method :number_failures_kept_unnumbered

      def self.with_setup_lock(db_path)
        File.open("#{db_path}.setup-lock", File::RDWR | File::CREAT, 0o644) do |lock|
          lock.flock(File::LOCK_EX)
          yield
        end
      end
      private_class_method :with_setup_lock

      def self.configure(db)
        db.busy_timeout = 5000
        db.execute("PRAGMA journal_mode=WAL")
        db.execute("PRAGMA foreign_keys=ON")
        db
      end
      private_class_method :configure

      def self.add_column_if_missing(db, table, column, type)
        columns = db.execute("PRAGMA table_info(#{table})").map { |row| row[1] }
        return if columns.include?(column)

        db.execute("ALTER TABLE #{table} ADD COLUMN #{column} #{type}")
      end
      private_class_method :add_column_if_missing
    end
  end
end
