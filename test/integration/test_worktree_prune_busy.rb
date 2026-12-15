# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/pruned_project"
require "fun_ci/jobs/locks"

# AT-14.20: prune refuses, removing nothing, while a run or a job holds any of
# the project's locks: a slot's, a job's, a waiting mark's, a branch's turn
# or a waiting suite's ticket, or one of the folder an older fun-ci kept.
class TestWorktreePruneBusy < Minitest::Test
  TURN = "0123456789abcdef"
  TICKET = "00000000000000000007-00000000000000000042.lock"
  LOCK_FILE = FunCi::Pipeline::LockFile

  def setup = @project = PrunedProject.new
  def teardown = @project.remove

  def test_should_refuse_while_a_run_holds_a_slot
    held = @project.pool(2).acquire("abc1234")

    assert_raises(FunCi::Pipeline::WorktreePrune::Busy) { @project.prune }
  ensure
    held.release
  end

  def test_should_say_which_slot_a_run_holds
    held = @project.pool(1).acquire("abc1234")
    error = assert_raises(FunCi::Pipeline::WorktreePrune::Busy) { @project.prune }

    assert_equal "fun-ci is running something in #{held.path}", error.message
  ensure
    held.release
  end

  def test_should_leave_every_slot_in_place_while_a_run_holds_one
    @project.check_out_slots(2)
    held = @project.pool(1).acquire("abc1234")
    assert_raises(FunCi::Pipeline::WorktreePrune::Busy) { @project.prune }

    assert_equal 2, Dir.glob(@project.fixture.within("worktrees/slot-?")).size
  ensure
    held.release
  end

  def test_should_refuse_while_a_job_runs
    held = FunCi::Jobs::Locks.new(@project.worktrees.jobs_root).take("soak")

    assert_raises(FunCi::Pipeline::WorktreePrune::Busy) { @project.prune }
  ensure
    held.release
  end

  def test_should_refuse_while_a_slow_suite_holds_its_branch_s_turn
    held = LOCK_FILE.take(@project.fixture.within("slow/#{TURN}.lock"))

    assert_raises(FunCi::Pipeline::WorktreePrune::Busy) { @project.prune }
  ensure
    held.close
  end

  def test_should_refuse_while_a_waiting_suite_holds_its_ticket
    held = LOCK_FILE.take(@project.fixture.within("slow/#{TURN}/#{TICKET}"))

    assert_raises(FunCi::Pipeline::WorktreePrune::Busy) { @project.prune }
  ensure
    held.close
  end

  def test_should_refuse_while_a_slow_suite_waits_in_a_slot
    held = LOCK_FILE.take(@project.fixture.within("worktrees/waiting/slot-0.lock"))

    assert_raises(FunCi::Pipeline::WorktreePrune::Busy) { @project.prune }
  ensure
    held.close
  end

  def test_should_refuse_while_a_run_holds_a_slot_of_the_folder_an_older_fun_ci_kept
    held = LOCK_FILE.take(File.join(@project.repository, "fun-ci", "worktrees", "slot-0.lock"))

    assert_raises(FunCi::Pipeline::WorktreePrune::Busy) { @project.prune }
  ensure
    held.close
  end

  def test_should_remove_nothing_of_the_older_folder_while_a_run_holds_a_slot
    slot = @project.legacy_worktree("worktrees/slot-0")
    File.write("#{slot}.lock", "")
    held = @project.pool(1).acquire("abc1234")
    assert_raises(FunCi::Pipeline::WorktreePrune::Busy) { @project.prune }

    assert_path_exists slot
  ensure
    held.release
  end
end
