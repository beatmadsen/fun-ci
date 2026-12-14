# frozen_string_literal: true

require "fileutils"
require_relative "folder_inventory"
require_relative "../pipeline/lock_file"
require_relative "../pipeline/slow_turns"

module FunCi
  module Leftovers
    # Removes fun-ci's entries in a project folder, each under the lock that
    # guards it (architecture.md, Removing a lock file never leaves two
    # holders), then the record, fun-ci's emptied folders and the folder
    # (acceptance-tests.md, AT-14.10, AT-14.13). The project's entries stay,
    # and so do the folders holding them. Answers :removed once every entry of
    # fun-ci's went, and :in_use when a held lock kept one.
    class FolderRemoval
      # delete_worktree: deletes a worktree, here as a folder.
      def initialize(folder, delete_worktree: FileUtils.method(:rm_rf))
        @inventory = FolderInventory.new(folder)
        @delete_worktree = delete_worktree
      end

      def remove
        remove_guarded(@inventory.worktrees, @inventory.marks)
        @inventory.turns.each { |stem| Pipeline::SlowTurns.new(File.dirname(stem)).remove_if_free(File.basename(stem)) }
        (@inventory.own - [@inventory.record]).empty? ? remove_folder : :in_use
      end

      private

      def remove_guarded(worktrees, marks)
        @inventory.guarded.each { |path| guarded(path) { remove_entries(path, worktrees, marks[path]) } }
      end

      # A worktree whose lock is missing gets one, which guards its removal
      # as any other.
      def guarded(path, &)
        lock = "#{path}.lock"
        Pipeline::LockFile.take_if_free(lock)&.close
        Pipeline::LockFile.remove_if_free(lock, &)
      end

      # The worktree at the path when it is fun-ci's, and the slot's waiting
      # mark, if any.
      def remove_entries(path, worktrees, mark)
        @delete_worktree.call(path) if worktrees.include?(path)
        Pipeline::LockFile.remove_if_free(mark, &Pipeline::TurnQueue::NOTHING_GUARDED) if mark
      end

      def remove_folder
        FileUtils.rm_f(@inventory.record)
        folders = FolderInventory::SUBFOLDERS.map { |relative| @inventory.within(relative) }
        [*folders, @inventory.folder].each { |folder| remove_if_empty(folder) }
        :removed
      end

      def remove_if_empty(folder)
        Dir.rmdir(folder)
      rescue Errno::ENOTEMPTY, Errno::ENOENT
        # A folder holding something stays, and one already gone is gone.
      end
    end
  end
end
