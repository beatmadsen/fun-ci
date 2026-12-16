# frozen_string_literal: true

require_relative "pipeline_run"
require_relative "stage_job"
require_relative "run_status"
require_relative "write_trouble"
require_relative "null_recorder"
require_relative "project_runs"
require_relative "retention"
require_relative "trunk_recording"
require_relative "evidence_recording"
require_relative "database"

module FunCi
  module Persistence
    class DbRecorder
      include TrunkRecording
      include EvidenceRecording

      KEPT_RUNS = Retention::KEPT_RUNS

      attr_reader :db, :db_path, :pipeline_run_id, :trouble

      def self.for_background(db_path, pipeline_run_id, trouble: WriteTrouble.silent(db_path))
        db = Database.connection(db_path)
        new(db, pipeline_run_id: pipeline_run_id, trouble: trouble)
      end

      # `trouble` decides what a refused write does; by default, nothing is said.
      def initialize(db, pipeline_run_id: nil, trouble: nil)
        @db = db
        @db_path = db.filename("main")
        @pipeline_run_id = pipeline_run_id
        @trouble = trouble || WriteTrouble.silent(@db_path)
      end

      # Says what goes wrong writing to the database on `out` from now on.
      def report_trouble_to(out)
        @trouble = WriteTrouble.new(out, @db_path)
      end

      # The block's value, or nil when the database refused a write in it.
      def tolerating(&) = @trouble.guard(&)

      def close
        @db.close
      rescue StandardError
        nil
      end

      # Notes this process as the one running the pipeline, so cancelling can stop it.
      def create_run(commit_hash:, branch:, project_path: nil)
        tolerating do
          @pipeline_run_id = PipelineRun.create(@db, commit_hash: commit_hash, branch: branch,
                                                     project_path: project_path)
          PipelineRun.store_trigger_pid(@db, @pipeline_run_id, Process.pid)
          Retention.apply(@db, project_path) if project_path
          @pipeline_run_id
        end
      end

      def stage_process(job_id, pid)
        tolerating { StageJob.store_pid(@db, job_id, pid) }
      end

      # Once it has exited its pid may be reused, so a cancel must not signal it.
      def foreground_done
        tolerating { PipelineRun.store_trigger_pid(@db, @pipeline_run_id, nil) }
      end

      def slot_taken(lock_file)
        tolerating { PipelineRun.store_slot_lock(@db, @pipeline_run_id, lock_file) }
      end

      def start_stage(stage, budget: nil)
        schedule_stage(stage, budget: budget).tap { |job_id| stage_started(job_id) if job_id }
      end

      # A stage that waits before it starts, as a slow suite does for its turn.
      def schedule_stage(stage, budget: nil)
        return nil unless @pipeline_run_id

        tolerating do
          ensure_running
          StageJob.create(@db, pipeline_run_id: @pipeline_run_id, stage: stage, budget: budget)
        end
      end

      # Records a slow suite started once its turn comes; false when its run
      # was cancelled while it waited. One whose stage could not be recorded,
      # or whose start the database refused, starts.
      def started_in_turn?(job_id)
        return true unless job_id

        tolerating { StageJob.started_in_turn?(@db, job_id) } != false
      end

      # Where this run's commit arrived on its branch (Persistence::Arrival); 0 when not known.
      def arrival_place = (@pipeline_run_id && tolerating { PipelineRun.arrival_place(@db, @pipeline_run_id) }) || 0

      # Records the stage's outcome, then settles the run's status from its stages.
      def end_stage(job_id, status)
        tolerating do
          StageJob.update_status(@db, job_id, status)
          RunStatus.settle(@db, @pipeline_run_id)
        end
      end

      private

      def stage_started(job_id)
        tolerating { StageJob.update_status(@db, job_id, "running") }
      end

      def ensure_running
        run = PipelineRun.find(@db, @pipeline_run_id)
        return unless run && run[:status] == "scheduled"

        PipelineRun.update_status(@db, @pipeline_run_id, "running")
      end
    end
  end
end
