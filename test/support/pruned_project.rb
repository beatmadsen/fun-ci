# frozen_string_literal: true

require "fileutils"
require "tmpdir"
require_relative "fake_leftover_git"
require_relative "project_folder_fixture"
require "fun_ci/pipeline/worktree_pool"
require "fun_ci/pipeline/worktree_prune"

# A project folder in a state folder of a test's own, as plain `fun-ci prune`
# meets it: a pool that checks out worktrees as git writes their .git files,
# and a stand-in for git, with the repository's `fun-ci/` folder beside it.
class PrunedProject
  # What Pipeline::Worktrees answers prune: the project's folder and repository.
  Worktrees = Struct.new(:folder, :repository, :pruned) do
    def root = File.join(folder, "worktrees")
    def jobs_root = File.join(folder, "jobs")

    def check_out(path, _sha, **)
      FileUtils.mkdir_p(path)
      File.write(File.join(path, ".git"), "gitdir: #{repository}/worktrees/#{File.basename(path)}\n")
    end

    # Plain prune never has git forget a worktree whose folder is missing.
    def prune = pruned << :pruned
  end

  # Removes a worktree as git does, then lets the block run, once: a run
  # starting meanwhile.
  class GitWithARunStarting < FakeLeftoverGit
    def initialize(&starting)
      super()
      @starting = starting
    end

    def remove_worktree(repository, path)
      super
      starting = @starting
      @starting = nil
      starting&.call
    end
  end

  attr_reader :worktrees, :git, :fixture

  def initialize(git: FakeLeftoverGit.new)
    @base = File.realpath(Dir.mktmpdir("prune"))
    FileUtils.mkdir_p(repository)
    @fixture = ProjectFolderFixture.new(state, repository)
    @worktrees = Worktrees.new(@fixture.path, repository, [])
    @git = git
  end

  def repository = File.join(@base, "app", ".git")
  def state = File.join(@base, "state")
  def remove = FileUtils.rm_rf(@base)

  def pool(size, waiter: -> {}) = FunCi::Pipeline::WorktreePool.new(@worktrees, size: size, waiter: waiter)

  # Slots a pool checked out and let go.
  def check_out_slots(count)
    slots = Array.new(count) { pool(count).acquire("abc1234") }
    slots.each(&:release)
  end

  # The path of a worktree of the repository's old `fun-ci/` folder.
  def legacy_worktree(relative)
    path = File.join(repository, "fun-ci", relative)
    @worktrees.check_out(path, nil)
    path
  end

  def prune = FunCi::Pipeline::WorktreePrune.new(@worktrees, git: @git).run
end
