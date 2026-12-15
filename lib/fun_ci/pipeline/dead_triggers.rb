# frozen_string_literal: true

require_relative "../evidence/process_table"

module FunCi
  module Pipeline
    # Which unfinished runs have lost their trigger (acceptance-tests.md,
    # AT-14.7): its process is gone, or its pid now names a process that
    # started after the run was recorded.
    class DeadTriggers
      # The console polls each second, so the second test, which reads the
      # process table, is made only for a run older than this. It bounds that
      # cost, not the span in which a pid stays unused: under a gate's load
      # pids come round in about two minutes. A cancel makes it at any age (own?).
      REUSE_AFTER = 3600
      # A trigger records its run after it starts, so its start looks later
      # only through rounding: ps counts whole seconds, and created_at is kept
      # to the second.
      START_SLACK = 5

      # alive: whether a pid names a running process; process_table: what ps lists now.
      def initialize(alive:, process_table: Evidence::ProcessTable.method(:now))
        @alive = alive
        @process_table = process_table
        @rows = nil
      end

      # The runs among `unfinished` whose trigger is gone, at `now`.
      def among(unfinished, now) = unfinished.select { |run| gone?(run, now) }

      # Whether `rows` (ps's, read at `now`) list the run's trigger pid as a
      # process that started by the time the run was recorded: the trigger
      # itself, at any age. `run` answers trigger_pid and created_at.
      def self.own?(run, rows, now)
        row = rows.find { |candidate| candidate.pid == run.trigger_pid }
        !row.nil? && !started_late?(row, run, now)
      end

      def self.started_late?(row, run, now) = now - row.seconds > run.created_at + START_SLACK

      private

      def gone?(run, now)
        return true unless @alive.call(run.trigger_pid)

        now - run.created_at > REUSE_AFTER && replaced?(run, now)
      end

      def replaced?(run, now)
        row = rows.find { |candidate| candidate.pid == run.trigger_pid }
        !row.nil? && DeadTriggers.started_late?(row, run, now)
      end

      def rows = (@rows ||= @process_table.call)
    end
  end
end
