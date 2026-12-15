# frozen_string_literal: true

module FunCi
  module Pipeline
    # A worktree's .git file, which names git's entry for the worktree under
    # the repository's git directory. git's removal stopped part way (by a
    # read-only folder, or killed) can leave the file gone, or naming an entry
    # git dropped, and git then checks out nothing there.
    class WorktreeLink
      ENTRY = /\Agitdir: (.+)$/

      def initialize(worktree)
        @path = File.join(worktree, ".git")
      end

      # Whether it is a file naming an entry git still has.
      def working?
        entry = File.read(@path)[ENTRY, 1]
        !entry.nil? && File.directory?(File.expand_path(entry, File.dirname(@path)))
      rescue Errno::ENOENT, Errno::EISDIR, Errno::ENOTDIR
        false
      end
    end
  end
end
