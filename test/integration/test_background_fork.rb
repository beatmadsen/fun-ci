# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/persistence/database"
require "fun_ci/persistence/pipeline_recorder"
require "fun_ci/pipeline/background_fork"
require "fun_ci/pipeline/in_place"

# The parent names the slow suite's forked child in the run as well, so a
# child that dies before naming itself is still found by the check of dead
# slow suites.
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

  private

  def launch
    db_path = File.join(@dir, "test.sqlite3")
    recorder = FunCi::Persistence::DbRecorder.new(FunCi::Persistence::Database.connection(db_path))
    fork = FunCi::Pipeline::BackgroundFork.new(recorder, FunCi::Pipeline::InPlace.new(@dir).acquire("abc1234"),
                                               fork: ->(&_child) { CHILD })
    fork.launch(db_path: db_path, pipeline_run_id: @run_id, job_id: @job_id, executor: nil)
  end
end
