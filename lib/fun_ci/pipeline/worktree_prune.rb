# frozen_string_literal: true

require_relative "slot_lock"
require_relative "worktrees"
require_relative "../leftovers/folder_removal"
require_relative "../leftovers/git"
require_relative "../leftovers/kinds/legacy_folders"
require_relative "../leftovers/machine"
require_relative "../leftovers/project_entries"

module FunCi
  module Pipeline
    # Removes fun-ci's entries for a project (acceptance-tests.md, AT-14.20):
    # its worktrees, each through git, with the locks, waiting marks, turn
    # files and record in its folder under the state folder, and what an
    # older fun-ci kept in its repository's `fun-ci/` folder. It refuses,
    # removing nothing, while a run or a job holds a lock. A run that takes an
    # entry after that keeps it (Leftovers::FolderRemoval takes each entry's
    # lock); the rest goes. It has git forget no worktree but those it removes.
    class WorktreePrune
      class Busy < StandardError; end

      # removed: how many worktrees went; kept: whether a run took an entry
      # meanwhile, which stays.
      Outcome = Data.define(:removed, :kept)

      # git: Leftovers::Git, which removes a worktree with git's entry for it.
      def initialize(worktrees, git: nil)
        @worktrees = worktrees
        @git = git
      end

      def run
        entries = Leftovers::ProjectEntries.new(@worktrees.folder, @worktrees.repository)
        refuse_while_held(entries.locks)
        worktrees = entries.worktrees
        answers = remove
        Outcome.new(removed: worktrees.count { |path| !File.exist?(path) }, kept: answers.include?(:in_use))
      end

      private

      def refuse_while_held(locks)
        held = locks.find { |lock| SlotLock.held?(lock) }
        raise Busy, "fun-ci is running something in #{held.delete_suffix(".lock")}" if held
      end

      def remove
        deleting = ->(path) { git.remove_worktree(@worktrees.repository, path) }
        folder = Leftovers::FolderRemoval.new(@worktrees.folder, delete_worktree: deleting).remove
        [folder, legacy.remove_folder(@worktrees.repository)]
      end

      def legacy = Leftovers::Kinds::LegacyFolders.new(machine, git: git)
      def machine = Leftovers::Machine.new(state_dir: state_dir, db: nil, now: Time.now)
      def git = @git ||= Leftovers::Git.new(state_dir)
      def state_dir = File.dirname(@worktrees.folder, 2)
    end
  end
end
