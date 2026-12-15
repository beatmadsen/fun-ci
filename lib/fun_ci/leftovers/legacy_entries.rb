# frozen_string_literal: true

require_relative "git"
require_relative "kinds/legacy_folders"
require_relative "legacy_place"
require_relative "trace"

module FunCi
  module Leftovers
    # What fun-ci before 2.4 kept in a repository's git directory, in
    # `<repository>/fun-ci/` (Kinds::LegacyFolders): the worktrees of its
    # slots and jobs, and the lock beside each. Anything else there is the
    # project's.
    class LegacyEntries
      ENTRIES = Kinds::LegacyFolders::ENTRIES

      def initialize(repository)
        @repository = repository
      end

      # The worktrees of this repository, as they are now.
      def worktrees = ENTRIES.flat_map { |dir, name| in_folder(dir, name).select { |path| worktree?(path) } }

      # The lock files, whether or not a worktree is beside each.
      def locks = ENTRIES.flat_map { |dir, name| lock_files(dir, name) }

      def own = worktrees + locks

      private

      def in_folder(dir, name)
        children(dir).grep(name).map { |child| File.join(root, dir, child) }.select { |path| directory?(path) }
      end

      def lock_files(dir, name)
        locks = children(dir).select { |child| child.end_with?(".lock") && name.match?(child.delete_suffix(".lock")) }
        locks.map { |child| File.join(root, dir, child) }.select { |path| File.lstat(path).file? }
      end

      def worktree?(path) = Trace.named_commons(File.join(path, ".git")).include?(Git.real(@repository))

      def root = LegacyPlace.path(@repository)

      def directory?(path) = File.lstat(path).directory?

      # None where the folder at the place is not fun-ci's (LegacyPlace).
      def children(dir)
        return [] unless LegacyPlace.fun_ci_s?(@repository)

        Dir.children(File.join(root, dir)).sort
      rescue Errno::ENOENT, Errno::ENOTDIR
        []
      end
    end
  end
end
