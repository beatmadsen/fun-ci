# frozen_string_literal: true

require_relative "../folder_inventory"
require_relative "../folder_leftover"
require_relative "../folder_removal"
require_relative "../gone"
require_relative "../own_entries"
require_relative "../trace"

module FunCi
  module Leftovers
    module Kinds
      # The folder of a repository that is gone (Gone.path?), once nothing in
      # it was used for a week (acceptance-tests.md, AT-14.13). Its worktrees
      # go as folders, since git's entries for them went with the repository.
      # A folder traced to no repository is never this kind's.
      class GoneRepositories
        # exist: whether a path exists, as Gone.path? takes it.
        def initialize(machine, exist: File.method(:exist?))
          @machine = machine
          @exist = exist
        end

        def leftovers
          folders = OwnEntries.new(@machine.state_dir).project_folders
          folders.filter_map { |folder| leftover(FolderInventory.new(folder)) }
        end

        def remove(leftover)
          return :in_use unless gone_repository(FolderInventory.new(leftover.path))

          FolderRemoval.new(leftover.path).remove
        end

        private

        def leftover(inventory)
          repository = gone_repository(inventory)
          repository && FolderLeftover.of(self, inventory, "the folder of #{repository}, which is gone")
        end

        # The repository the folder was for, when it is gone and the folder
        # unused for a week; nil otherwise.
        def gone_repository(inventory)
          repository = Trace.repository(inventory.folder)
          return nil unless repository && Gone.path?(repository, exist: @exist)

          repository if inventory.unused_for_a_week?(@machine.now)
        end
      end
    end
  end
end
