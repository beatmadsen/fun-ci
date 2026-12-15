# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/pruned_project"

# AT-14.20: a run that takes a slot between prune's look at the locks and its
# removal of that slot keeps it, and prune goes on with the rest. The
# stand-in for git has a run take a slot as it removes the first.
class TestWorktreePruneMeanwhile < Minitest::Test
  def setup
    @run = nil
    git = PrunedProject::GitWithARunStarting.new { @run = @project.pool(2).acquire("abc1234") }
    @project = PrunedProject.new(git: git)
    @project.check_out_slots(2)
  end

  def teardown
    @run&.release
    @project.remove
  end

  def test_should_keep_the_slot_a_run_took_meanwhile
    @project.prune

    assert_path_exists @project.fixture.within("worktrees/slot-1")
  end

  def test_should_remove_the_slot_no_run_took
    @project.prune

    refute_path_exists @project.fixture.within("worktrees/slot-0")
  end

  def test_should_count_only_the_worktrees_it_removed
    assert_equal 1, @project.prune.removed
  end

  def test_should_say_it_kept_what_a_run_took
    assert @project.prune.kept
  end
end
