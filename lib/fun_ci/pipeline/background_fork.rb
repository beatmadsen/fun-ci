# frozen_string_literal: true

require_relative "../persistence/pipeline_recorder"
require_relative "../persistence/pipeline_run"

module FunCi
  module Pipeline
    # Runs the slow suite in a forked child. A child must not inherit an open
    # SQLite connection, so the parent's recorder is closed before the fork and
    # #launch answers a fresh one for the parent to carry on with. The slot was
    # shared for the slow suite before the fork; after it, each process drops
    # the other's share and keeps its own.
    class BackgroundFork
      # fork: Process.fork's, answering the child's pid in the parent.
      def initialize(recorder, slot, fork: Process.method(:fork))
        @recorder = recorder
        @slot = slot
        @fork = fork
      end

      def launch(db_path:, pipeline_run_id:, job_id:, executor:)
        @recorder.close
        pid = @fork.call { run_in_child(db_path, pipeline_run_id, job_id, executor) }
        @slot.release
        Process.detach(pid)
        reopened = Persistence::DbRecorder.for_background(db_path, pipeline_run_id, trouble: @recorder.trouble)
        reopened.tolerating { Persistence::PipelineRun.fork_started(reopened.db, pipeline_run_id, pid) }
        reopened
      end

      private

      # Records its own pid before the slow suite starts, so a cancel can't
      # miss it, and forgets it once the suite's end is recorded, so the run
      # never names it once it has exited. The parent records it too, so a
      # child that dies before recording it is still named, for the check of
      # dead slow suites.
      def run_in_child(db_path, pipeline_run_id, job_id, executor)
        @slot.release
        recorder = Persistence::DbRecorder.for_background(db_path, pipeline_run_id)
        recorder.tolerating { Persistence::PipelineRun.fork_started(recorder.db, pipeline_run_id, Process.pid) }
        executor.call(recorder, job_id)
        recorder.tolerating { Persistence::PipelineRun.fork_ended(recorder.db, pipeline_run_id) }
        recorder.close
      end
    end
  end
end
