# frozen_string_literal: true

require_relative "../evidence/outcome"
require_relative "../evidence/document"

module FunCi
  module Pipeline
    # Records a stage that has finished, whichever process ran it: a failed
    # stage's evidence first, so whoever sees the outcome can read why, then
    # how it exited, then the outcome. Called while the stage still holds its
    # slot and stage directory, which the collector reads.
    class StageEnd
      # What running a stage answered: its output, its Process::Status (nil
      # when it was killed over budget), and for an overrun, what was found
      # before the kill.
      Finished = Data.define(:output, :status, :timed_out, :overrun)

      class Finished
        def initialize(overrun: nil, **) = super
      end

      # A failed stage's state in the words `status --json` uses.
      STATES = { "failed" => "failed", "timed_out" => "over_budget" }.freeze

      def initialize(recorder, job_id, collector)
        @recorder = recorder
        @job_id = job_id
        @collector = collector
      end

      # Answers the outcome recorded: completed, failed or timed_out. Its
      # leader was reaped as it ended (Leader), so from then until the end
      # is recorded the row names an id that is free once its group is
      # empty, a gap of milliseconds that no check closes.
      def record(finished)
        result = outcome(finished)
        ended(finished) unless result == "completed"
        keep_exit(finished.status) if finished.status
        @recorder.end_stage(@job_id, result)
        result
      end

      private

      def outcome(finished)
        return "timed_out" if finished.timed_out

        finished.status.success? ? "completed" : "failed"
      end

      # The stage's process group has ended (ProcessRunner), so its id is
      # forgotten before the evidence, which takes seconds, is collected: a
      # cancel meanwhile signals nothing and still records the stage cancelled.
      def ended(finished)
        @recorder.stage_process(@job_id, nil)
        keep_evidence(finished)
      end

      # Whatever goes wrong collecting the evidence is kept as a problem, and
      # the outcome is recorded all the same.
      def keep_evidence(finished)
        @recorder.keep_evidence(@job_id, @collector.collect(finished.output, ending(finished)))
        @recorder.keep_raw(@job_id, @collector.masked(finished.output))
      rescue StandardError => e
        @recorder.keep_evidence(@job_id, Evidence::Document.broken("#{e.class}: #{e.message}"))
      end

      def ending(finished)
        status = finished.status
        Evidence::Outcome.new(state: STATES.fetch(outcome(finished)), exit_status: status&.exitstatus,
                              signal: status&.termsig && Signal.signame(status.termsig),
                              alongside: @recorder.alongside(@job_id),
                              elsewhere: @recorder.alongside_elsewhere(@job_id), overrun: finished.overrun)
      end

      def keep_exit(status)
        signal = status.termsig && Signal.signame(status.termsig)
        @recorder.keep_exit(@job_id, status.exitstatus, signal)
      end
    end
  end
end
