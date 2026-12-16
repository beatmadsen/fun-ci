# frozen_string_literal: true

require "open3"
require "digest"
require_relative "folder_tree"
require_relative "git_environment"
require_relative "worktree_link"
require_relative "../persistence/state_dir"

module FunCi
  module Pipeline
    # The git commands a worktree slot needs, run against the project's
    # repository. The worktrees live in fun-ci's state directory, one place
    # per repository (all its git worktrees share it), and not under .git/,
    # which tools such as Vite refuse to serve files from.
    class Worktrees
      class GitError < StandardError; end

      # A project folder's name: the repository's name and a digest of its git
      # common directory, so every checkout of a repository shares one folder.
      def self.folder_name(common) = "#{File.basename(File.dirname(common))}-#{Digest::SHA256.hexdigest(common)[0, 12]}"

      # state_dir: fun-ci's own (Persistence::StateDir).
      def initialize(project_root, state_dir: Persistence::StateDir.path(ENV))
        @project_root = project_root
        @state_dir = state_dir
      end

      # <state>/projects/<Worktrees.folder_name>: fun-ci's folder for the repository.
      def folder = File.join(@state_dir, "projects", Worktrees.folder_name(repository))

      # The real path of the repository's git common directory, which names its
      # folder and the job runs of every checkout of it (Jobs::Checkout); asked
      # of git once.
      def repository
        @repository ||= File.realpath(File.expand_path(git(@project_root, "rev-parse", "--git-common-dir").strip,
                                                       @project_root))
      end

      def root = File.join(folder, "worktrees")

      # Where each daily and weekly job has a worktree of its own (Jobs::Locks).
      def jobs_root = File.join(folder, "jobs")

      # Where each branch's slow suites take turns (SlowTurns).
      def slow_turns_root = File.join(folder, "slow")

      # Where fun-ci before 2.4 kept the worktrees: under the git directory.
      def legacy_dir = File.join(repository, "fun-ci")

      # Leaves +path+ as a clean detached checkout of +sha+. Ignored files stay,
      # so caches such as vendor/bundle survive between runs in the same slot,
      # except under the +clean+ paths when +sha+ doesn't descend from the
      # slot's last commit: those are outputs only as right as the commit that
      # made them. Answers whether the slot is cold: a worktree it made, which
      # has no caches, or one it cleaned. A slot that is no worktree git can
      # check out in, as git's removal stopped part way leaves one, it makes
      # again; so it does, once, a slot git refused to check out in, as a git
      # that died leaves one with its index locked, and raises GitError when
      # that fails too. The caller holds the slot's lock (WorktreePool,
      # Jobs::Locks).
      def check_out(path, sha, clean: [])
        return remake(path, sha).then { true } unless WorktreeLink.new(path).working?

        reused(path, sha, clean)
      end

      # The full SHA of the newest commit of the local +branch+, or nil when the
      # repository has no such branch (it was deleted, or never existed).
      def head(branch)
        out, status = Open3.capture2(GitEnvironment::CLEAN, "git", "rev-parse", "--verify", "-q",
                                     "refs/heads/#{branch}^{commit}", chdir: @project_root)
        out.strip if status.success?
      end

      private

      # The slot checked out where it is, or made again when git refuses.
      def reused(path, sha, clean)
        checked_out_cold?(path, sha, clean)
      rescue GitError
        remake(path, sha).then { true }
      end

      def checked_out_cold?(path, sha, clean)
        moved_off = clean.any? && !descends?(path, sha)
        git(path, "checkout", "--detach", "--force", sha)
        git(path, "clean", "-fd")
        return false unless moved_off

        git(path, "clean", "-fdX", "--", *clean)
        true
      end

      # Whether +sha+ descends from the commit checked out at +path+.
      def descends?(path, sha)
        last = git(path, "rev-parse", "HEAD").strip
        _, status = Open3.capture2e(GitEnvironment::CLEAN, "git", "merge-base", "--is-ancestor", last, sha, chdir: path)
        status.success?
      end

      # Whatever is at the path goes, read-only folders too, before git adds
      # the worktree there. git drops its own entry for a worktree whose
      # folder is gone, index.lock and all, and reuses the entry's name.
      def remake(path, sha)
        FolderTree.new(path).remove
        add(path, sha)
      end

      def add(path, sha) = git(@project_root, "worktree", "add", "--detach", "--force", path, sha)

      def git(dir, *args)
        output, status = Open3.capture2e(GitEnvironment::CLEAN, "git", *args, chdir: dir)
        raise GitError, "git #{args.join(" ")}: #{output}" unless status.success?

        output
      end
    end
  end
end
