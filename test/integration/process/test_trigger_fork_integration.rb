# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/forking_trigger_kit"
require_relative "../../support/check_across_the_fork"

# The real fork-based background path. Every other trigger test injects a
# launcher; these fork like production (ForkingTriggerKit).
class TestTriggerForkIntegration < Minitest::Test
  include ForkingTriggerKit

  def test_the_forked_child_records_the_slow_suite_it_ran
    run_pipeline

    assert_equal("completed", with_db { |db| slow_status(db) })
  end

  def test_the_pipeline_passes_with_the_real_forking_launcher
    assert_equal 0, run_pipeline
  end

  def test_the_fast_suite_is_recorded_after_the_slow_suite_is_forked
    run_pipeline

    assert_equal("completed", with_db { |db| stage_status(db, "fast") })
  end

  def test_the_slot_is_free_once_the_forked_slow_suite_has_finished
    lock = File.join(@dir, "slot.lock")
    run_pipeline(lock: lock)
    @children.each(&:join)

    assert(File.open(lock) { |file| file.flock(File::LOCK_EX | File::LOCK_NB) })
  end

  def test_a_check_still_going_when_the_slow_suite_forks_is_recorded_once
    fast_started = Queue.new
    runner = announcing_fast(fast_started)
    run_pipeline(runner: runner, trunk: CheckAcrossTheFork.new(fast_started))

    assert_equal([[1]], with_db { |db| db.execute("SELECT COUNT(*) FROM trunk_checks") })
  end

  # The slow suite waits on a pipe, so the child is still running when the
  # waiter is looked for, and exits only when the test lets it.
  def test_the_launcher_reaps_its_child_when_the_slow_suite_ends
    run_pipeline_held.close

    assert_predicate @children.first.value, :success?
  end

  private

  def announcing_fast(queue)
    lambda do |cmd|
      queue << true if cmd.include?("fast.sh")
      PASS
    end
  end

  def slow_status(db)
    @children.each(&:join)
    stage_status(db, "slow")
  end

  def stage_status(db, stage)
    run_id = FunCi::Persistence::PipelineRun.find_by_commit(db, "abc1234").first[:id]
    db.execute("SELECT status FROM stage_jobs WHERE pipeline_run_id = ? AND stage = ?", [run_id, stage]).dig(0, 0)
  end
end
