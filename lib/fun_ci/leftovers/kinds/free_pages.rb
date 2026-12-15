# frozen_string_literal: true

require_relative "../leftover"
require_relative "../../persistence/active_runs"
require_relative "../../persistence/active_jobs"
require_relative "../../persistence/free_space"
require_relative "../../persistence/state_dir"

module FunCi
  module Leftovers
    module Kinds
      # The database file's free pages (acceptance-tests.md, AT-14.18): SQLite
      # keeps them in the file until a VACUUM, which holds the database for
      # as long as it takes, so it runs once a quarter of the file is free
      # and no run or job is active.
      class FreePages
        def initialize(machine)
          @machine = machine
        end

        def leftovers
          return [] if @machine.db.nil? || active?

          space = Persistence::FreeSpace.of(@machine.db)
          space.worth_returning? ? [leftover(space)] : []
        end

        def remove(_leftover)
          return :in_use if active? || !Persistence::FreeSpace.of(@machine.db).worth_returning?

          @machine.db.execute("VACUUM")
          @machine.db.execute("PRAGMA wal_checkpoint(TRUNCATE)")
          :removed
        end

        private

        def leftover(space)
          reason = "#{space.free} of #{space.total} pages free"
          path = File.join(@machine.state_dir, Persistence::StateDir::DATABASE)
          Leftover.new(kind: self, path: path, reason: reason, bytes: space.bytes)
        end

        def active?
          queries = ["pipeline_runs WHERE #{Persistence::ActiveRuns::ACTIVE}", "job_runs WHERE #{Persistence::ActiveJobs::ACTIVE}"]
          queries.any? { |from| @machine.db.get_first_value("SELECT 1 FROM #{from} LIMIT 1") }
        end
      end
    end
  end
end
