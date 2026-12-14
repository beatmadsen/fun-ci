# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/leftovers/git"

# The git commands the leftovers run against a repository's git directory,
# through a runner that answers git's output and whether it succeeded: which
# argv each call hands it, and how git's output is read.
class TestLeftoverGitCommands < Minitest::Test
  STATE = "/fun-ci-state"
  REPOSITORY = "/code/app/.git"
  SLOT = "#{STATE}/projects/app-0123456789ab/worktrees/slot-1".freeze
  LISTING = <<~PORCELAIN.freeze
    worktree /code/app
    HEAD 625932312aa1006f52faf52c8ca8df66d05052f4
    branch refs/heads/main

    worktree /code/app-review
    HEAD 625932312aa1006f52faf52c8ca8df66d05052f4
    detached

    worktree #{SLOT}
    HEAD 625932312aa1006f52faf52c8ca8df66d05052f4
    detached

    worktree /code/app/.git/fun-ci/worktrees/slot-0
    HEAD 625932312aa1006f52faf52c8ca8df66d05052f4
    detached

  PORCELAIN

  HEADS = "#{"a" * 40}\n#{"b" * 40}\n#{"a" * 40}\n".freeze
  REPLIES = {
    "worktree list --porcelain" => LISTING,
    "for-each-ref --format=%(objectname) refs/heads" => HEADS,
    "ls-tree --name-only #{"a" * 40}" => ".fun-ci/daily/browser.sh\n.fun-ci/daily/sub\n.fun-ci/weekly/wk.sh\n",
    "ls-tree --name-only #{"b" * 40}" => ".fun-ci/daily/browser.sh\n.fun-ci/daily/gone-job.sh\n"
  }.freeze

  def setup
    @calls = []
  end

  def test_should_list_the_worktrees_of_the_repository_named_as_its_git_directory
    git.checkouts(REPOSITORY)

    assert_equal [["git", "-C", REPOSITORY, "--git-dir=#{REPOSITORY}", "worktree", "list", "--porcelain"]], @calls
  end

  def test_should_leave_fun_ci_s_own_worktrees_out_of_the_checkouts
    assert_equal ["/code/app", "/code/app-review"], git.checkouts(REPOSITORY)
  end

  def test_should_remove_a_worktree_git_knows_through_git_with_force
    git.remove_worktree(REPOSITORY, SLOT)

    assert_equal ["git", "-C", REPOSITORY, "--git-dir=#{REPOSITORY}", "worktree", "remove", "--force", SLOT],
                 @calls.last
  end

  def test_should_refuse_a_path_that_leads_outside_fun_ci_s_folders_before_running_git
    git = FunCi::Leftovers::Git.new(STATE, runner: ->(argv) { flunk "ran #{argv.join(" ")}" })

    assert_raises(FunCi::Leftovers::Git::Error) { git.remove_worktree(REPOSITORY, "#{STATE}/projects/../../code/app") }
  end

  def test_should_read_the_job_folders_of_each_branch_head_once
    git.branch_jobs(REPOSITORY)

    commands = @calls.map { |argv| argv.drop(4) }
    assert_equal [%w[for-each-ref --format=%(objectname) refs/heads],
                  ["ls-tree", "--name-only", "a" * 40, ".fun-ci/daily/", ".fun-ci/weekly/"],
                  ["ls-tree", "--name-only", "b" * 40, ".fun-ci/daily/", ".fun-ci/weekly/"]], commands
  end

  def test_should_name_each_job_whose_script_a_branch_head_has
    assert_equal %w[browser gone-job wk], git.branch_jobs(REPOSITORY)
  end

  def test_should_raise_git_s_complaint_when_git_fails
    git = FunCi::Leftovers::Git.new(STATE, runner: ->(_argv) { ["fatal: not a git repository", false] })

    error = assert_raises(FunCi::Leftovers::Git::Error) { git.checkouts(REPOSITORY) }
    assert_includes error.message, "fatal: not a git repository"
  end

  private

  def git = FunCi::Leftovers::Git.new(STATE, runner: method(:answer))

  def answer(argv)
    @calls << argv
    [REPLIES.fetch(argv[4, 3].join(" "), ""), true]
  end
end
