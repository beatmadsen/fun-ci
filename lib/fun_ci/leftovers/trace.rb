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
      # The .git files of a slot's worktree and a job's, each naming
      # <common dir>/worktrees/<id>.
      WORKTREE_LINKS = %w[worktrees/slot-*/.git jobs/*/.git].freeze

      # The repository's git common directory, or nil when nothing in the
      # folder names one it is named for.
      def self.repository(folder)
        Pipeline::RepositoryRecord.read(folder) || through_worktrees(folder)
      end

      def self.through_worktrees(folder)
        name = File.basename(folder)
        candidates(folder).find { |common| Pipeline::Worktrees.folder_name(common) == name }
      end

      def self.candidates(folder)
        links = WORKTREE_LINKS.flat_map { |pattern| Dir.glob(File.join(folder, pattern)).sort }
        links.lazy.flat_map { |link| named_commons(link) }
      end

      # The common directory as the link names it (relative to the worktree,
      # where git wrote it so), then its real path.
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
      private_class_method :through_worktrees, :candidates, :named_commons, :gitdir, :real_path
    end
  end
end
