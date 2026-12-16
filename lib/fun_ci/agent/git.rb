# frozen_string_literal: true

require "open3"
require_relative "../pipeline/git_environment"
require_relative "../jobs/committed"

module FunCi
  module Agent
    # The project's git, as agent commands ask it: which commit a revision
    # names, that commit's subject, the directory the project is in, and its repository.
    class Git
      def initialize(dir)
        @dir = dir
      end

      def resolve(rev) = git("rev-parse", "--verify", "--quiet", "#{rev}^{commit}")
      def subject(sha) = git("log", "-1", "--format=%s", sha).to_s
      def toplevel = File.realpath(git("rev-parse", "--show-toplevel"))

      # The jobs the commit holds, asked of the project's top directory, since
      # an agent runs from any folder of it (Jobs::Committed); outside a
      # repository, the directory's own, as the console asks of one.
      def jobs(rev) = Jobs::Committed.new(top || @dir).jobs(rev)

      # The real path of the repository's git common directory, which every
      # checkout of it shares (Pipeline::Worktrees#repository), or nil when git fails.
      def repository
        common = git("rev-parse", "--git-common-dir")
        common && File.realpath(File.expand_path(common, @dir))
      end

      # The branch checked out, as the git hooks name it: "" when HEAD is
      # detached, which trigger names (Pipeline::Commit).
      def branch = git("branch", "--show-current").to_s

      private

      def top
        path = git("rev-parse", "--show-toplevel")
        path && File.realpath(path)
      end

      # Its first line of output, or nil when git fails.
      def git(*)
        output, status = Open3.capture2(Pipeline::GitEnvironment::CLEAN, "git", *, chdir: @dir, err: File::NULL)
        status.success? ? output.lines.first&.chomp : nil
      end
    end
  end
end
