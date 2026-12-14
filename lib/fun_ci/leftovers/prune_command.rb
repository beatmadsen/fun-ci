# frozen_string_literal: true

require_relative "prune_options"
require_relative "catalogue"
require_relative "listing"
require_relative "own_entries"
require_relative "../persistence/read_only_database"
require_relative "../pipeline/worktree_prune"

module FunCi
  module Leftovers
    # `fun-ci prune`: with no options, this project's worktrees; with
    # --leftovers --dry-run, the machine's leftovers listed, with nothing
    # written (acceptance-tests.md, AT-14.4). Answers the exit code.
    class PruneCommand
      # state_dir: fun-ci's (Persistence::StateDir); project_dir: where it runs.
      def initialize(io:, state_dir:, project_dir:)
        @io = io
        @state_dir = state_dir
        @project_dir = project_dir
      end

      def run(args)
        PruneOptions.parse(args).dry_run ? dry_run : project_worktrees
      rescue PruneOptions::Invalid => e
        @io.stderr.puts "fun-ci prune: #{e.message}"
        64
      end

      private

      def dry_run
        db = Persistence::ReadOnlyDatabase.open(File.join(@state_dir, "db.sqlite3"))
        machine = Machine.new(state_dir: @state_dir, db: db, now: Time.now)
        leftovers = Catalogue.leftovers(machine)
        @io.stdout.puts Listing.new(@state_dir, leftovers, OwnEntries.new(@state_dir).worktrees).lines
        0
      ensure
        db&.close
      end

      def project_worktrees
        removed = Pipeline::WorktreePrune.new(Pipeline::Worktrees.new(@project_dir)).run
        @io.stdout.puts "Removed #{removed} fun-ci worktree#{"s" unless removed == 1}."
        0
      rescue Pipeline::WorktreePrune::Busy, Pipeline::Worktrees::GitError => e
        @io.stderr.puts "fun-ci prune: #{e.message}"
        1
      end
    end
  end
end
