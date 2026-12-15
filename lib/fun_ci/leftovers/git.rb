# frozen_string_literal: true

require "fileutils"
require "open3"
require_relative "../jobs/folders"
require_relative "../pipeline/folder_tree"
require_relative "../pipeline/git_environment"

module FunCi
  module Leftovers
    # The git commands the leftovers run, each against a repository named as
    # its git common directory. It removes only fun-ci's own worktrees: those
    # under the state folder's projects/ and under the repository's fun-ci/,
    # where fun-ci before 2.4 kept them.
    class Git
      class Error < StandardError; end

      # Where a commit keeps its daily and weekly jobs' scripts (Jobs::Folders).
      JOB_FOLDERS = Jobs::Folders::CADENCES.map { |cadence| ".fun-ci/#{cadence}/" }.freeze
      ENVIRONMENT = Pipeline::GitEnvironment::CLEAN.merge("GIT_TERMINAL_PROMPT" => "0").freeze

      # Runs an argv, with no terminal to prompt on, and answers its output
      # and whether it succeeded.
      RUNNER = lambda do |argv|
        output, status = Open3.capture2e(ENVIRONMENT, *argv, stdin_data: "")
        [output, status.success?]
      end

      # state_dir: fun-ci's (Persistence::StateDir).
      def initialize(state_dir, runner: RUNNER)
        @state_dir = state_dir
        @runner = runner
      end

      # The repository's worktrees other than fun-ci's: its checkouts.
      def checkouts(repository) = worktrees(repository).reject { |path| fun_ci_s?(repository, path) }

      # The names of the jobs whose scripts any local branch's head has.
      def branch_jobs(repository)
        heads = git(repository, "for-each-ref", "--format=%(objectname)", "refs/heads").lines.map(&:chomp)
        heads.uniq.flat_map { |sha| head_jobs(repository, sha) }.uniq.sort
      end

      # Removes one of fun-ci's worktrees with git's entry for it, or, when git
      # has no entry for the path, the folder, read-only folders in it too.
      # Raises Error on any other path, before running git or changing a
      # thing, and when the worktree is still there afterwards.
      def remove_worktree(repository, path)
        target = Git.real(path)
        raise Error, "#{path} is not one of fun-ci's worktrees, so it stays" unless fun_ci_s?(repository, target)

        tree = Pipeline::FolderTree.new(target)
        remove_tree(repository, tree, target)
        raise Error, "#{path} is still there after its removal" if tree.there?
      end

      # The path with every link resolved, as git records a worktree's; the
      # missing part of it as written.
      def self.real(path)
        File.realpath(path)
      rescue SystemCallError
        expanded = File.expand_path(path)
        parent = File.dirname(expanded)
        parent == expanded ? expanded : File.join(real(parent), File.basename(expanded))
      end

      private

      # git removes a worktree it knows only once its folders are writable.
      # The worktree's contents go first and its .git last, so a removal cut
      # short leaves a worktree still known as fun-ci's by its .git.
      def remove_tree(repository, tree, target)
        tree.open_up
        tree.remove_all_but(".git")
        known = worktrees(repository).include?(target)
        known ? git(repository, "worktree", "remove", "--force", target) : tree.remove
      rescue SystemCallError => e
        raise Error, "#{target}: #{e.message}"
      end

      def head_jobs(repository, sha)
        paths = git(repository, "ls-tree", "--name-only", sha, *JOB_FOLDERS).lines.map(&:chomp)
        paths.select { |path| path.end_with?(".sh") }.map { |path| File.basename(path, ".sh") }
      end

      def worktrees(repository)
        listing = git(repository, "worktree", "list", "--porcelain")
        listing.lines.filter_map { |line| line[/\Aworktree (.+)$/, 1] }
      end

      def fun_ci_s?(repository, path)
        roots = [File.join(Git.real(@state_dir), "projects"), File.join(Git.real(repository), "fun-ci")]
        roots.any? { |root| path.start_with?("#{root}/") }
      end

      def git(repository, *args)
        output, succeeded = @runner.call(["git", "-C", repository, "--git-dir=#{repository}", *args])
        raise Error, "git #{args.join(" ")} in #{repository}: #{output}" unless succeeded

        output
      end
    end
  end
end
