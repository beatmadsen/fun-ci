# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/persistence/database"
require "fun_ci/persistence/pipeline_recorder"
require "fun_ci/pipeline/background_fork"
require "fun_ci/pipeline/in_place"

# The slow suite's forked child names itself in the run before the suite starts,
# so a cancel can't miss it; the parent names it as well, so a child that dies
# before naming itself is still found by the check of dead slow suites.
class TestBackgroundFork < Minitest::Test
  include DatabaseTestSetup
  include PipelineTestHelpers

  # The pid a fork that starts no child answers: no process of this test's.
  CHILD = 4848

  def setup
    setup_test_db
    @run_id = create_pipeline_run("abc1234", "main", "running")
    @job_id = create_stage_job(@run_id, "slow", "running")
  end

  def teardown = teardown_test_db

  def test_should_name_a_forked_child_that_has_not_named_itself
    launch.close

    assert_equal CHILD, FunCi::Persistence::PipelineRun.find(@db, @run_id)[:pid]
  end

  # A fork that runs the child's block here, where the parent has not yet named it.
  def test_should_name_the_child_in_the_run_before_the_slow_suite_starts
    named = []
    executor = ->(_recorder, _job_id) { named << FunCi::Persistence::PipelineRun.find(@db, @run_id)[:pid] }
    launch(fork: ->(&child) { child.call.then { CHILD } }, executor: executor).close

    assert_equal [Process.pid], named
  end

  def test_should_forget_the_child_once_the_slow_suite_has_ended
    executor = ->(_recorder, job_id) { FunCi::Persistence::StageJob.update_status(@db, job_id, "completed") }
    launch(fork: ->(&child) { child.call.then { CHILD } }, executor: executor).close

    assert_nil FunCi::Persistence::PipelineRun.find(@db, @run_id)[:pid]
  end

  private

  def launch(fork: ->(&_child) { CHILD }, executor: nil)
    db_path = File.join(@dir, "test.sqlite3")
    recorder = FunCi::Persistence::DbRecorder.new(FunCi::Persistence::Database.connection(db_path))
    background = FunCi::Pipeline::BackgroundFork.new(recorder, FunCi::Pipeline::InPlace.new(@dir).acquire("abc1234"),
                                                     fork: fork)
    background.launch(db_path: db_path, pipeline_run_id: @run_id, job_id: @job_id, executor: executor)
  end
end
