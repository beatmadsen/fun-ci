# frozen_string_literal: true

require_relative "../folder_inventory"
require_relative "../folder_leftover"
require_relative "../folder_removal"
require_relative "../own_entries"

module FunCi
  module Leftovers
    module Kinds
      # A project folder holding no worktree, whose lock files, queue folders
      # and record are all older than a week: fun-ci's entries in it are
      # leftovers, and the folder goes once nothing else is in it
      # (acceptance-tests.md, AT-14.10).
      class BareFolders
        CAUSE = "a project folder with no worktree"

        def initialize(machine)
          @machine = machine
        end

        def leftovers
          folders = OwnEntries.new(@machine.state_dir).project_folders
          bare = folders.map { |folder| FolderInventory.new(folder) }.select { |inventory| bare?(inventory) }
          bare.map { |inventory| FolderLeftover.of(self, inventory, CAUSE) }
        end

        def remove(leftover)
          return :in_use unless bare?(FolderInventory.new(leftover.path))

          FolderRemoval.new(leftover.path).remove
        end

        private

        def bare?(inventory) = inventory.worktrees.empty? && inventory.unused_for_a_week?(@machine.now)
      end
    end
  end
end
