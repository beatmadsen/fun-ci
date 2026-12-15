# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/pruned_project"
require "fun_ci/leftovers/project_prune"
require "fun_ci/pipeline/trigger_params"
require "stringio"

# What `fun-ci prune` says and answers in a project (acceptance-tests.md,
# AT-14.20), against real files and a stand-in for git.
class TestProjectPrune < Minitest::Test
  # A git that fails removing a worktree.
  class FailingGit < FakeLeftoverGit
    def remove_worktree(_repository, _path) = raise(FunCi::Leftovers::Git::Error, "git worktree remove: it failed")
  end

  def setup
    @project = PrunedProject.new
    @io = FunCi::Pipeline::Io.new(stdout: StringIO.new, stderr: StringIO.new)
  end

  def teardown = @project.remove

  def test_should_say_how_many_worktrees_it_removed
    @project.check_out_slots(2)

    assert_equal [0, "Removed 2 fun-ci worktrees.\n"], [prune, @io.stdout.string]
  end

  def test_should_say_one_worktree_in_the_singular
    @project.check_out_slots(1)
    prune

    assert_equal "Removed 1 fun-ci worktree.\n", @io.stdout.string
  end

  def test_should_say_it_kept_what_a_run_took_meanwhile
    @project.check_out_slots(2)
    prune(git: PrunedProject::GitWithARunStarting.new { @run = @project.pool(2).acquire("abc1234") })

    assert_equal "Removed 1 fun-ci worktree; kept the ones a run took meanwhile.\n", @io.stdout.string
  ensure
    @run&.release
  end

  def test_should_fail_saying_which_slot_a_run_holds
    held = @project.pool(1).acquire("abc1234")

    assert_equal [1, "fun-ci prune: fun-ci is running something in #{held.path}\n"], [prune, @io.stderr.string]
  ensure
    held.release
  end

  def test_should_fail_saying_why_git_could_not_remove_a_worktree
    @project.check_out_slots(1)

    assert_equal [1, "fun-ci prune: git worktree remove: it failed\n"], [prune(git: FailingGit.new), @io.stderr.string]
  end

  def test_should_list_the_entries_of_a_dry_run_and_the_total
    @project.check_out_slots(1)
    prune(dry_run: true)

    assert_match(%r{\A\s*\d+\S*  projects/app-\h{12}/worktrees/slot-0\n.*\nTotal: \d+\S*\n\z}m, @io.stdout.string)
  end

  def test_should_remove_nothing_in_a_dry_run
    @project.check_out_slots(1)
    prune(dry_run: true)

    assert_path_exists @project.fixture.within("worktrees/slot-0")
  end

  # A bare repository holding its worktrees, one of which is named fun-ci.
  def test_should_leave_the_files_of_a_checkout_at_the_older_folder_s_place
    lock = File.join(@project.repository, "fun-ci", "jobs", "Gemfile.lock")
    FileUtils.mkdir_p(File.dirname(lock))
    File.write(lock, "")
    File.write(File.join(@project.repository, "fun-ci", ".git"), "gitdir: #{@project.repository}/worktrees/fun-ci\n")
    prune

    assert File.exist?(lock)
  end

  private

  def prune(dry_run: false, git: @project.git, **)
    FunCi::Leftovers::ProjectPrune.new(io: @io, worktrees: @project.worktrees, git: git).run(dry_run: dry_run)
  end
end
