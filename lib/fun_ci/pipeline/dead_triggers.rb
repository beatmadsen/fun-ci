# frozen_string_literal: true

require_relative "../evidence/process_table"

module FunCi
  module Pipeline
    # Which unfinished runs have lost their trigger (acceptance-tests.md,
    # AT-14.7): its process is gone, or its pid now names a process that
    # started after the run was recorded. That second test reads the process
    # table, so it is made only for a run older than an hour, the span in
    # which a pid is not reused in practice.
    class DeadTriggers
      REUSE_AFTER = 3600
      # A trigger starts before it records its run; ps counts whole seconds.
      START_SLACK = 60

      # alive: whether a pid names a running process; process_table: what ps lists now.
      def initialize(alive:, process_table: Evidence::ProcessTable.method(:now))
        @alive = alive
        @process_table = process_table
        @rows = nil
      end

      # The runs among `unfinished` whose trigger is gone, at `now`.
      def among(unfinished, now) = unfinished.select { |run| gone?(run, now) }

      private

      def gone?(run, now)
        return true unless @alive.call(run.trigger_pid)

        now - run.created_at > REUSE_AFTER && replaced?(run, now)
      end

      def replaced?(run, now)
        row = rows.find { |candidate| candidate.pid == run.trigger_pid }
        !row.nil? && now - row.seconds > run.created_at + START_SLACK
      end

      def rows = (@rows ||= @process_table.call)
    end
  end
end
