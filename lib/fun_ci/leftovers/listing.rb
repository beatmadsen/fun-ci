# frozen_string_literal: true

require_relative "size"

module FunCi
  module Leftovers
    # The lines `fun-ci prune --leftovers --dry-run` prints (acceptance-tests.md,
    # AT-14.4): each leftover as its size, its place (under the state folder
    # when it is there) and its reason; then the total, and the worktrees kept
    # as caches, which are those no leftover takes.
    class Listing
      # worktrees: the paths of every worktree fun-ci keeps (OwnEntries).
      def initialize(state_dir, leftovers, worktrees)
        @state_dir = state_dir
        @leftovers = leftovers
        @worktrees = worktrees
      end

      def lines
        return ["No leftovers.", kept] if @leftovers.empty?

        [*@leftovers.map { |leftover| line(leftover) }, total, kept]
      end

      private

      def line(leftover) = "#{format("%4s", Size.words(leftover.bytes))}  #{place(leftover.path)}  #{leftover.reason}"
      def place(path) = path.delete_prefix("#{@state_dir}/")
      def total = "Total: #{Size.words(@leftovers.sum(&:bytes))}"

      def kept
        count = @worktrees.count { |worktree| @leftovers.none? { |leftover| takes?(leftover.path, worktree) } }
        count == 1 ? "Kept: 1 worktree in use as a cache" : "Kept: #{count} worktrees in use as caches"
      end

      def takes?(path, worktree) = worktree == path || worktree.start_with?("#{path}/")
    end
  end
end
