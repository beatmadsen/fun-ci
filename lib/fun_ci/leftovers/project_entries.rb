# frozen_string_literal: true

require_relative "folder_inventory"
require_relative "legacy_entries"
require_relative "own_entries"

module FunCi
  module Leftovers
    # fun-ci's entries for one project, which plain `fun-ci prune` removes
    # (acceptance-tests.md, AT-14.20): those in its folder under the state
    # folder (FolderInventory) and those in its repository's old `fun-ci/`
    # folder (LegacyEntries). Each answer reads them as they are now.
    class ProjectEntries
      # folder: the project's folder under the state folder; repository: its
      # git common directory.
      def initialize(folder, repository)
        @inventory = FolderInventory.new(folder)
        @legacy = LegacyEntries.new(repository)
        @entries = OwnEntries.new(File.dirname(folder, 2))
      end

      def worktrees = @inventory.worktrees + @legacy.worktrees

      # Every lock file a run or a job may hold: the folder's, and the tickets
      # of its branches' queues.
      def locks = @inventory.locks + tickets + @legacy.locks

      def own = @inventory.own + @legacy.own

      private

      def tickets = @inventory.turns.flat_map { |stem| @entries.tickets(stem) }
    end
  end
end
