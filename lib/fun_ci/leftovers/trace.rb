# frozen_string_literal: true

require_relative "../pipeline/repository_record"
require_relative "../pipeline/worktrees"

module FunCi
  module Leftovers
    # Which repository a project folder under the state directory is for
    # (architecture.md, State and its lifetimes): the one its record names, or,
    # in a folder fun-ci 2.5.0 made before records, the one a worktree in it
    # belongs to. Either is trusted only when the folder is named for it.
    module Trace
      # A slot's worktree and a job's, each holding a .git file that names
      # <common dir>/worktrees/<id>.
      WORKTREES = %w[worktrees/slot-* jobs/*].freeze

      # The repository's git common directory, or nil when nothing in the
      # folder names one it is named for.
      def self.repository(folder)
        Pipeline::RepositoryRecord.read(folder) || through_worktrees(folder)
      end

      # The git common directory the .git file of `worktree` names, when the
      # project folder `folder` is named for it; nil otherwise, as when the
      # .git is a folder or names another repository.
      def self.worktree_repository(worktree, folder)
        name = File.basename(folder)
        named_commons(File.join(worktree, ".git")).find { |common| Pipeline::Worktrees.folder_name(common) == name }
      end

      def self.through_worktrees(folder)
        worktrees = WORKTREES.flat_map { |pattern| Dir.glob(File.join(folder, pattern)).sort }
        worktrees.lazy.filter_map { |worktree| worktree_repository(worktree, folder) }.first
      end

      # The git common directory the .git file `link` names, as it names it
      # (relative to the worktree, where git wrote it so), then its real path;
      # none when `link` is no file naming a gitdir.
      def self.named_commons(link)
        target = gitdir(link)
        return [] unless target

        worktree_entry = File.expand_path(target, File.dirname(link))
        literal = File.dirname(worktree_entry, 2)
        [literal, real_path(literal)].compact
      end

      def self.gitdir(link)
        File.read(link)[/\Agitdir: (.+)$/, 1]
      rescue SystemCallError
        nil
      end

      def self.real_path(path)
        File.realpath(path)
      rescue SystemCallError
        nil
      end
      private_class_method :through_worktrees, :gitdir, :real_path
    end
  end
end
