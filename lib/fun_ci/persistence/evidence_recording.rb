# frozen_string_literal: true

require "json"
require_relative "stage_job"
require_relative "raw_outputs"

module FunCi
  module Persistence
    # What a run keeps of a failed stage (architecture.md, "Evidence of a
    # failed stage"). Expects @db and @db_path, and #tolerating.
    module EvidenceRecording
      # Keeps a failed stage's evidence, and the output's tail where an older
      # fun-ci sharing the database reads it.
      def keep_evidence(job_id, document)
        tolerating do
          StageJob.keep_evidence(@db, job_id, JSON.generate(document.to_h))
          StageJob.keep_output(@db, job_id, document.tail)
        end
      end

      # Keeps what a failed stage printed, masked and cut to its window.
      def keep_raw(job_id, text)
        tolerating { RawOutputs.beside(@db_path).write(job_id, text) }
      end

      # The stages that shared the slot with this one (architecture.md, "Evidence of a failed stage").
      def alongside(job_id) = tolerating { StageJob.alongside(@db, job_id) } || []
      def alongside_elsewhere(job_id) = tolerating { StageJob.alongside_elsewhere(@db, job_id) } || []

      def keep_exit(job_id, exit_status, signal)
        tolerating { StageJob.keep_exit(@db, job_id, exit_status, signal) }
      end
    end
  end
end
