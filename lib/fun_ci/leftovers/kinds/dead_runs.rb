# frozen_string_literal: true

require_relative "../leftover"
require_relative "../../persistence/unfinished_runs"
require_relative "../../pipeline/dead_triggers"
require_relative "../../pipeline/stage_dir_owner"

module FunCi
  module Leftovers
    module Kinds
      # A run whose trigger's process is gone while a stage of it still reads
      # running, or that began no stage (acceptance-tests.md, AT-14.7). The
      # same runs the console's poll records; removing one records it. The
      # database it is given may be a read-only snapshot, so listing only reads.
      class DeadRuns
        # alive: whether a pid names a running process; process_table: what ps lists now.
        def initialize(machine, alive: Pipeline::StageDirOwner.method(:alive?),
                       process_table: Evidence::ProcessTable.method(:now))
          @machine = machine
          @triggers = -> { Pipeline::DeadTriggers.new(alive: alive, process_table: process_table) }
        end

        def leftovers = dead_runs.map { |run| listing(run) }

        # Records the run, unless it is no longer one whose trigger is gone.
        def remove(leftover)
          run = dead_runs.find { |candidate| listing(candidate).path == leftover.path }
          return :in_use if run.nil?

          Persistence::UnfinishedRuns.died(@machine.db, run)
          :removed
        end

        private

        def dead_runs
          return [] if @machine.db.nil?

          unfinished = Persistence::UnfinishedRuns.with_trigger(@machine.db)
          @triggers.call.among(unfinished, @machine.now)
        end

        def listing(run)
          path = "#{run.project_path || "an unknown checkout"}: run #{run.id}"
          Leftover.new(kind: self, path: path, reason: reason(run), bytes: 0)
        end

        def reason(run)
          return "its process is gone before any stage" if run.stage_count.zero?
          return "its process is gone between stages" if run.stages.empty?

          "its process is gone, #{run.stages.map { |stage| "#{stage.name} still #{stage.status}" }.join(", ")}"
        end
      end
    end
  end
end
