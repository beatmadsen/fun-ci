# frozen_string_literal: true

require "fileutils"
require_relative "lock_file"
require_relative "worktrees"

module FunCi
  module Pipeline
    # Removes every slot of a project's worktree pool and every daily or
    # weekly job's worktree, those an older fun-ci kept under the git
    # directory too, and git's entries for them, when no run or job holds one. It takes each slot's lock first, so a run
    # starting meanwhile waits until the slot is gone and then checks it out
    # afresh.
    class WorktreePrune
      class Busy < StandardError; end

      # open: opens a lock file for prune (LockFile.take_if_free).
      def initialize(worktrees, open: LockFile::OPEN)
        @worktrees = worktrees
        @open = open
      end

      # How many worktrees it removed. Raises Busy, removing nothing, while a
      # run or a job holds one.
      def run
        locks = take_locks
        locks.each { |lock| FileUtils.rm_rf(lock.path.delete_suffix(".lock")) }
        @worktrees.prune
        locks.size
      ensure
        locks&.each(&:close)
      end

      private

      # Every slot's lock, or none: on the first slot a run holds, it lets go
      # of the locks it took before raising Busy.
      def take_locks
        slot_paths.each_with_object([]) do |path, locks|
          lock = LockFile.take_if_free("#{path}.lock", open: @open)
          next locks << lock if lock

          locks.each(&:close)
          raise Busy, "fun-ci is running something in #{path}"
        end
      end

      def slot_paths
        patterns.flat_map { |pattern| Dir.glob(pattern) }.map { |path| path.delete_suffix(".lock") }.uniq
      end

      def patterns
        legacy = @worktrees.legacy_dir
        [File.join(@worktrees.root, "slot-*"), File.join(@worktrees.jobs_root, "*"),
         File.join(legacy, "worktrees", "slot-*"), File.join(legacy, "jobs", "*")]
      end
    end
  end
end
