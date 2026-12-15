# frozen_string_literal: true

require_relative "prune_options"
require_relative "catalogue"
require_relative "cleanup_wording"
require_relative "daily_command"
require_relative "listing"
require_relative "own_entries"
require_relative "sweep"
require_relative "wording"
require_relative "../persistence/database"
require_relative "../persistence/state_dir"
require_relative "../persistence/read_only_database"
require_relative "project_prune"

module FunCi
  module Leftovers
    # `fun-ci prune`: with no options, fun-ci's entries for this project
    # removed (AT-14.20); with --leftovers, the machine's leftovers removed
    # (acceptance-tests.md, AT-14.9), and with --daily too, removed once a day
    # at most (AT-14.19); with --dry-run, either listed, with nothing written
    # (AT-14.4). Answers the exit code.
    class PruneCommand
      # Raised when the database can't be opened and set up.
      class Unopened < StandardError; end

      # state_dir: fun-ci's (Persistence::StateDir); project_dir: where it runs.
      def initialize(io:, state_dir:, project_dir:)
        @io = io
        @state_dir = state_dir
        @project_dir = project_dir
      end

      def run(args)
        options = PruneOptions.parse(args)
        options.leftovers ? leftovers(options) : project_entries(options)
      rescue PruneOptions::Invalid => e
        failed(e, 64)
      rescue Unopened => e
        failed(e, 1)
      end

      private

      def leftovers(options)
        return dry_run if options.dry_run

        options.daily ? migrated { |db| DailyCommand.new(@state_dir, db).run } : migrated { |db| sweep(db) }
        0
      end

      # Ends with the last daily cleanup, read from a database that has its table.
      def dry_run
        db = Persistence::ReadOnlyDatabase.open(database_path)
        finding = Catalogue.finding(machine(db))
        @io.stdout.puts Listing.new(@state_dir, finding, OwnEntries.new(@state_dir).worktrees).lines
        @io.stdout.puts CleanupWording.line(db && Persistence::LeftoverSweeps.new(db).last)
        0
      ensure
        db&.close
      end

      # The database opened and migrated, as other commands do: nothing is
      # removed on the word of the dry run's snapshot.
      def migrated
        db = opening { connected }
        opening { Persistence::Database.migrate!(db) }
        yield db
      ensure
        db&.close
      end

      # Each step's line as it happens, then the total removed. An error
      # removing a leftover is one of those lines; it changes no exit code.
      def sweep(db)
        wording = Wording.new(@state_dir)
        outcome = Sweep.new(machine(db)).remove { |step| @io.stdout.puts step.line(wording) }
        @io.stdout.puts "Total removed: #{Size.words(outcome.removed.sum(&:bytes))}"
      end

      def connected
        Persistence::StateDir.prepare(@state_dir)
        Persistence::Database.connection(database_path)
      end

      def opening
        yield
      rescue SQLite3::Exception, SystemCallError => e
        raise Unopened, "can't open the database #{database_path}: #{e.message}"
      end

      def machine(db) = Machine.new(state_dir: @state_dir, db: db, now: Time.now)
      def database_path = File.join(@state_dir, "db.sqlite3")

      def project_entries(options)
        worktrees = Pipeline::Worktrees.new(@project_dir, state_dir: @state_dir)
        ProjectPrune.new(io: @io, worktrees: worktrees).run(dry_run: options.dry_run)
      end

      def failed(error, code)
        @io.stderr.puts "fun-ci prune: #{error.message}"
        code
      end
    end
  end
end
