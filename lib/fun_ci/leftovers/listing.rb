# frozen_string_literal: true

require_relative "size"
require_relative "wording"

module FunCi
  module Leftovers
    # The lines `fun-ci prune --leftovers --dry-run` prints (acceptance-tests.md,
    # AT-14.4): each leftover as Wording says it, then the total; each kind it
    # couldn't list, and why; and the worktrees kept as caches, which are those
    # no leftover takes.
    class Listing
      # finding: the catalogue's (Catalogue.finding); worktrees: the paths of
      # every worktree fun-ci keeps (OwnEntries).
      def initialize(state_dir, finding, worktrees)
        @wording = Wording.new(state_dir)
        @leftovers = finding.leftovers
        @failures = finding.failures
        @worktrees = worktrees
      end

      def lines = [*listed, *@failures.map { |failure| failure.line(@wording) }, kept]

      private

      def listed
        return ["No leftovers."] if @leftovers.empty?

        [*@leftovers.map { |leftover| @wording.leftover(leftover) }, total]
      end

      def total = "Total: #{Size.words(@leftovers.sum(&:bytes))}"

      def kept
        count = @worktrees.count { |worktree| @leftovers.none? { |leftover| takes?(leftover.path, worktree) } }
        count == 1 ? "Kept: 1 worktree in use as a cache" : "Kept: #{count} worktrees in use as caches"
      end

      def takes?(path, worktree) = worktree == path || worktree.start_with?("#{path}/")
    end
  end
end
