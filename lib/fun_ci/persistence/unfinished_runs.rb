# frozen_string_literal: true

require "time"
require_relative "active_runs"
require_relative "run_status"

module FunCi
  module Persistence
    # A stage that has not ended, as it was when read.
    UnfinishedStage = Data.define(:id, :name, :status)

    # A run the trigger of which may be gone: its trigger's pid, the checkout
    # it ran for, when it was recorded, the stages that had not ended, and how
    # many stages it had begun.
    UnfinishedRun = Data.define(:id, :trigger_pid, :project_path, :created_at, :stages, :stage_count)

    # Runs that a dead trigger left unfinished, and recording them
    # (acceptance-tests.md, AT-14.7). A run is final once its status says so,
    # yet a stage of it can still be running: the slow suite's death settles
    # the run while the fast suite's trigger died with it. A slow suite with a
    # process of its own is no concern of the trigger's (ActiveRuns.slow_suites).
    module UnfinishedRuns
      ONES_OWN = "NOT (stage_jobs.stage = 'slow' AND pipeline_runs.pid IS NOT NULL)"
      UNFINISHED = "SELECT 1 FROM stage_jobs WHERE stage_jobs.pipeline_run_id = pipeline_runs.id " \
                   "AND stage_jobs.#{ActiveRuns::ACTIVE} AND #{ONES_OWN}".freeze
      # Not final, and nothing in it going or waiting, not even a slow suite with a process of its own.
      CUT_SHORT = "#{ActiveRuns::ACTIVE} AND NOT EXISTS (SELECT 1 FROM stage_jobs " \
                  "WHERE stage_jobs.pipeline_run_id = pipeline_runs.id AND stage_jobs.#{ActiveRuns::ACTIVE})".freeze

      # The runs with a trigger that have an unfinished stage, or are not final with every stage ended.
      def self.with_trigger(db)
        rows = db.execute("SELECT id, trigger_pid, project_path, created_at FROM pipeline_runs " \
                          "WHERE trigger_pid IS NOT NULL AND (EXISTS (#{UNFINISHED}) OR (#{CUT_SHORT})) ORDER BY id")
        rows.map { |row| read_run(db, row) }
      end

      # Records the run's unfinished stages failed, saying their process died,
      # and settles the run; a run cut short with no stage unfinished (it began
      # none, or each ended without failing) is recorded cancelled. Each
      # statement leaves what ended meanwhile as it ended.
      def self.died(db, run)
        run.stages.each { |stage| ActiveRuns.stage_died(db, stage.id) }
        RunStatus.settle(db, run.id)
        cancel_cut_short(db, run.id)
      end

      def self.cancel_cut_short(db, id)
        db.execute("UPDATE pipeline_runs SET status = 'cancelled', updated_at = ? WHERE id = ? AND #{CUT_SHORT}",
                   [Time.now.utc.iso8601, id])
      end
      private_class_method :cancel_cut_short

      def self.read_run(db, (id, pid, path, created))
        stages = db.execute("SELECT stage_jobs.id, stage_jobs.stage, stage_jobs.status FROM stage_jobs " \
                            "JOIN pipeline_runs ON pipeline_runs.id = stage_jobs.pipeline_run_id " \
                            "WHERE pipeline_runs.id = ? AND stage_jobs.#{ActiveRuns::ACTIVE} AND #{ONES_OWN} " \
                            "ORDER BY stage_jobs.id", [id])
        UnfinishedRun.new(id: id, trigger_pid: pid, project_path: path, created_at: Time.iso8601(created),
                          stages: stages.map { |row| UnfinishedStage.new(*row) }, stage_count: stage_count(db, id))
      end
      private_class_method :read_run

      def self.stage_count(db, id)
        db.get_first_value("SELECT COUNT(*) FROM stage_jobs WHERE pipeline_run_id = ?", [id])
      end
      private_class_method :stage_count
    end
  end
end
