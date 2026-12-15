# frozen_string_literal: true

require "time"
require_relative "arrival"

module FunCi
  module Persistence
    module PipelineRun
      COLUMNS = %i[id commit_hash branch status pid project_path created_at updated_at trunk_started_at
                   trigger_pid].freeze
      SELECT = "SELECT #{COLUMNS.join(", ")} FROM pipeline_runs".freeze

      def self.create(db, commit_hash:, branch:, project_path: nil)
        now = Time.now.utc.iso8601
        db.execute(
          "INSERT INTO pipeline_runs (commit_hash, branch, project_path, status, created_at, updated_at) " \
          "VALUES (?, ?, ?, 'scheduled', ?, ?)",
          [commit_hash, branch, project_path, now, now]
        )
        db.last_insert_row_id
      end

      def self.find(db, id)
        query(db, "WHERE id = ?", id).first
      end

      def self.find_by_branch(db, branch)
        query(db, "WHERE branch = ? ORDER BY id DESC", branch)
      end

      def self.find_by_commit(db, commit_hash)
        query(db, "WHERE commit_hash = ? ORDER BY id DESC", commit_hash)
      end

      # The forked slow suite's process.
      def self.store_pid(db, id, pid)
        db.execute("UPDATE pipeline_runs SET pid = ? WHERE id = ?", [pid, id])
      end

      SLOW_UNFINISHED = "EXISTS (SELECT 1 FROM stage_jobs WHERE pipeline_run_id = pipeline_runs.id " \
                        "AND stage = 'slow' AND status IN ('scheduled', 'running'))"

      # The forked slow suite's process, while its stage is unfinished: the
      # parent records it after forking, by which time the fork may be gone.
      def self.fork_started(db, id, pid)
        db.execute("UPDATE pipeline_runs SET pid = ? WHERE id = ? AND #{SLOW_UNFINISHED}", [pid, id])
      end

      def self.forget_fetch(db, id) = db.execute("UPDATE pipeline_runs SET fetch_pgid = NULL WHERE id = ?", [id])

      # Forgets the fork as it exits, once its stage's end is recorded; a
      # fork that dies before that stays named, for the check of dead slow
      # suites (RunCanceller#record_dead).
      def self.fork_ended(db, id)
        db.execute("UPDATE pipeline_runs SET pid = NULL WHERE id = ? AND NOT #{SLOW_UNFINISHED}", [id])
      end

      # The lock file of the worktree slot the run holds, numbered after
      # every slot any run took before, so the runs that recorded one lock
      # are in the order they took it.
      def self.store_slot_lock(db, id, path)
        db.execute("UPDATE pipeline_runs SET slot_lock = ?, " \
                   "slot_order = (SELECT COALESCE(MAX(slot_order), 0) + 1 FROM pipeline_runs) WHERE id = ?", [path, id])
      end

      # The process running the pipeline itself.
      def self.store_trigger_pid(db, id, pid)
        db.execute("UPDATE pipeline_runs SET trigger_pid = ? WHERE id = ?", [pid, id])
      end

      # When an agent last polled the run, waiting on it (acceptance-tests.md, AT-9.12).
      def self.mark_waited(db, id, at)
        db.execute("UPDATE pipeline_runs SET waited_at = ? WHERE id = ?", [at, id])
      end

      # When the run began checking its commit against the trunk (architecture.md, Checking against the trunk).
      def self.trunk_started(db, id, at)
        db.execute("UPDATE pipeline_runs SET trunk_started_at = ? WHERE id = ?", [at.utc.iso8601, id])
      end

      # The id of the first run of this run's commit on its branch: where the commit arrived.
      def self.arrival_place(db, id)
        db.get_first_value("SELECT #{Arrival::FIRST_RUN} FROM pipeline_runs WHERE id = ?", [id])
      end

      def self.update_status(db, id, new_status, at: Time.now)
        db.execute("UPDATE pipeline_runs SET status = ?, updated_at = ? WHERE id = ?", [new_status, at.utc.iso8601, id])
      end

      def self.recent(db, limit: 20)
        query(db, "ORDER BY id DESC LIMIT ?", limit)
      end

      # How many branches the board holds at most: those whose newest run
      # changed most recently, so old failures leave it in time.
      BOARD_BRANCHES = 20

      # How much a branch whose newest run has a status needs you: a failure most.
      NEEDING = "CASE status WHEN 'failed' THEN 0 WHEN 'timed_out' THEN 1 WHEN 'running' THEN 2 " \
                "WHEN 'scheduled' THEN 3 WHEN 'completed' THEN 4 ELSE 5 END"

      # Each branch's newest run.
      # Each branch's head: the newest run of the commit that arrived on it last (Arrival).
      HEADS = "SELECT MAX(id) FROM pipeline_runs WHERE #{Arrival::FIRST_RUN} IN " \
              "(SELECT MAX(#{Arrival::FIRST_RUN}) FROM pipeline_runs GROUP BY project_path, branch) " \
              "GROUP BY project_path, branch".freeze

      # The newest run of each of `limit` branches, of the `among` whose newest
      # run changed most recently: those that most need you, then those run
      # most recently, in that order.
      def self.branch_heads(db, limit:, among:)
        query(db, "WHERE id IN (SELECT id FROM pipeline_runs WHERE id IN (#{HEADS}) " \
                  "ORDER BY updated_at DESC, id DESC LIMIT ?) ORDER BY #{NEEDING}, id DESC LIMIT ?", among, limit)
      end

      # The runs of `head`'s branch up to it, newest first: not a run of an
      # older commit run again since.
      def self.leading_to(db, head, limit:)
        query(db, "WHERE project_path IS ? AND branch = ? AND id <= ? ORDER BY id DESC LIMIT ?",
              head[:project_path], head[:branch], head[:id], limit)
      end

      def self.query(db, clause, *params)
        db.execute("#{SELECT} #{clause}", params).map { |row| COLUMNS.zip(row).to_h }
      end
      private_class_method :query
    end
  end
end
