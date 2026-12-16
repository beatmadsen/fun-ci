# frozen_string_literal: true

require "time"

module FunCi
  module Console
    # Where a job stands (Jobs::Standing) as the protocol's `board` carries it
    # under `jobs`: protocol status names and epoch seconds, and how the user
    # hid it, for a hidden job the board shows. Formatting them is the
    # renderer's job.
    module JobMessage
      # The protocol's word for a Jobs::State, where it has one of its own:
      # a cancelled job is due again, and one it can't read is shown due.
      STATUS = { "over_budget" => "timeout", "cancelled" => "due", "unknown" => "due" }.freeze

      def self.from(standing, hidden: nil)
        { project: standing.project, name: standing.name, cadence: standing.cadence,
          status: STATUS.fetch(standing.state, standing.state), **run(standing),
          due_at: standing.due_at&.to_i, hidden: hidden }.compact
      end

      # What the latest run says: which, on what, and when; a run waiting its
      # turn (Jobs::Schedule) has not started, says when it starts, and has no
      # commit yet (Standing#sha is nil).
      def self.run(standing)
        return {} unless (run = standing.run)

        { run_id: run[:id], sha: standing.sha, branch: run[:branch], **times(run, standing.starts_at) }
      end

      def self.times(run, starts_at)
        return { starts_at: starts_at.to_i } if starts_at

        { started_at: epoch(run[:started_at]), updated_at: epoch(run[:completed_at] || run[:started_at]) }
      end

      def self.epoch(iso) = Time.parse(iso).to_i
      private_class_method :run, :times, :epoch
    end
  end
end
