# frozen_string_literal: true

require_relative "git"
require_relative "project_entries"
require_relative "project_listing"
require_relative "../pipeline/worktree_prune"

module FunCi
  module Leftovers
    # `fun-ci prune` with no --leftovers: fun-ci's entries for this project
    # removed, or with --dry-run listed (acceptance-tests.md, AT-14.20).
    # Answers the exit code.
    class ProjectPrune
      KEPT = "kept the ones a run took meanwhile"

      # worktrees: the project's (Pipeline::Worktrees); git: Leftovers::Git,
      # for the tests.
      def initialize(io:, worktrees:, git: nil)
        @io = io
        @worktrees = worktrees
        @git = git
      end

      def run(dry_run:)
        dry_run ? listed : removed
      rescue Pipeline::WorktreePrune::Busy, Pipeline::Worktrees::GitError, Git::Error => e
        @io.stderr.puts "fun-ci prune: #{e.message}"
        1
      end

      private

      def listed
        entries = ProjectEntries.new(@worktrees.folder, @worktrees.repository)
        @io.stdout.puts ProjectListing.new(File.dirname(@worktrees.folder, 2), entries).lines
        0
      end

      def removed
        outcome = Pipeline::WorktreePrune.new(@worktrees, git: @git).run
        @io.stdout.puts "Removed #{words(outcome.removed)}#{"; #{KEPT}" if outcome.kept}."
        0
      end

      def words(count) = "#{count} fun-ci worktree#{"s" unless count == 1}"
    end
  end
end
