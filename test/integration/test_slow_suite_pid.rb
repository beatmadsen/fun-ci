# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/persistence/database"
require "fun_ci/persistence/pipeline_run"

# A run names its forked slow suite's process only while the slow stage is
# unfinished: once its end is recorded, the fork exits and its pid may be
# handed out again.
class TestSlowSuitePid < Minitest::Test
  include DatabaseTestSetup
  include PipelineTestHelpers

  RUN = FunCi::Persistence::PipelineRun
  FORK = 4646

  def setup
    setup_test_db
    @run_id = create_pipeline_run("abc1234", "main", "running")
  end

  def teardown = teardown_test_db

  def test_should_forget_the_fork_once_the_slow_stage_has_ended
    create_stage_job(@run_id, "slow", "running", "completed")
    RUN.store_pid(@db, @run_id, FORK)
    RUN.fork_ended(@db, @run_id)

    assert_nil RUN.find(@db, @run_id)[:pid]
  end

  # Kept for the check of dead slow suites (RunCanceller#record_dead), which reads it.
  def test_should_keep_the_fork_while_the_slow_stage_is_unfinished
    create_stage_job(@run_id, "slow", "running")
    RUN.store_pid(@db, @run_id, FORK)
    RUN.fork_ended(@db, @run_id)

    assert_equal FORK, RUN.find(@db, @run_id)[:pid]
  end

  # The parent records the fork after forking, by which time the fork may have ended.
  def test_should_record_no_fork_whose_slow_stage_has_ended
    create_stage_job(@run_id, "slow", "running", "completed")
    RUN.fork_started(@db, @run_id, FORK)

    assert_nil RUN.find(@db, @run_id)[:pid]
  end

  def test_should_record_the_fork_while_its_slow_stage_waits_its_turn
    create_stage_job(@run_id, "slow")
    RUN.fork_started(@db, @run_id, FORK)

    assert_equal FORK, RUN.find(@db, @run_id)[:pid]
  end
end
