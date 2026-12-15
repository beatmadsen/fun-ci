# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/pruned_project"
require "fun_ci/jobs/locks"

# AT-14.20: pruning removes the project's worktrees and fun-ci's other entries
# in its folder, against real files and lock files and a stand-in for git. What
# it refuses while a lock is held: test_worktree_prune_busy.rb.
class TestWorktreePrune < Minitest::Test
  def setup = @project = PrunedProject.new
  def teardown = @project.remove

  def test_should_remove_every_slot_when_no_run_holds_one
    @project.check_out_slots(2)
    @project.prune

    assert_empty Dir.glob(@project.fixture.within("worktrees/slot-?"))
  end

  def test_should_remove_every_job_s_worktree_when_no_job_runs
    job = FunCi::Jobs::Locks.new(@project.worktrees.jobs_root).take("soak")
    @project.worktrees.check_out(job.path, nil)
    job.release
    @project.prune

    refute_path_exists @project.fixture.within("jobs/soak")
  end

  # fun-ci before 2.4 kept them under the git directory.
  def test_should_remove_the_slots_an_older_fun_ci_kept_under_the_git_directory
    slot = @project.legacy_worktree("worktrees/slot-0")
    File.write("#{slot}.lock", "")
    @project.prune

    refute_path_exists slot
  end

  def test_should_remove_the_job_worktrees_an_older_fun_ci_kept_under_the_git_directory
    job = @project.legacy_worktree("jobs/soak")
    File.write("#{job}.lock", "")
    @project.prune

    refute_path_exists job
  end

  def test_should_remove_a_worktree_of_the_older_folder_that_has_no_lock_beside_it
    slot = @project.legacy_worktree("worktrees/slot-0")
    @project.prune

    assert_equal [slot], @project.git.removals.map(&:last)
  end

  def test_should_remove_the_older_folder_once_its_worktrees_went
    @project.legacy_worktree("worktrees/slot-0")
    @project.prune

    refute_path_exists File.join(@project.repository, "fun-ci")
  end

  def test_should_remove_the_lock_files
    @project.check_out_slots(2)
    @project.prune

    assert_empty Dir.glob(@project.fixture.within("worktrees/*.lock"))
  end

  def test_should_remove_the_record_of_the_repository
    @project.fixture.record(changed: Time.now)
    @project.prune

    refute_path_exists @project.fixture.within("repository")
  end

  def test_should_remove_each_worktree_through_git
    @project.check_out_slots(1)
    @project.prune

    assert_equal [[@project.repository, @project.fixture.within("worktrees/slot-0")]], @project.git.removals
  end

  def test_should_run_no_git_worktree_prune
    @project.check_out_slots(1)
    @project.prune

    assert_empty @project.worktrees.pruned
  end

  def test_should_leave_a_link_in_jobs_and_make_no_lock_for_it
    link = @project.fixture.link("jobs/soak", @project.state)
    @project.prune

    assert_equal [true, false], [File.symlink?(link), File.exist?("#{link}.lock")]
  end

  def test_should_answer_how_many_worktrees_it_removed
    @project.check_out_slots(2)

    assert_equal 2, @project.prune.removed
  end

  def test_should_count_worktrees_not_locks
    @project.check_out_slots(1)
    @project.fixture.file("worktrees/slot-1.lock", changed: Time.now)

    assert_equal 1, @project.prune.removed
  end

  def test_should_count_the_worktrees_an_older_fun_ci_kept_under_the_git_directory
    File.write("#{@project.legacy_worktree("worktrees/slot-0")}.lock", "")

    assert_equal 1, @project.prune.removed
  end

  def test_should_remove_nothing_when_no_pipeline_ever_ran
    assert_equal 0, @project.prune.removed
  end

  def test_should_let_the_next_run_take_a_slot_after_pruning
    @project.check_out_slots(1)
    @project.prune
    slot = @project.pool(1).acquire("abc1234")

    assert Dir.exist?(slot.path)
  ensure
    slot&.release
  end
end
