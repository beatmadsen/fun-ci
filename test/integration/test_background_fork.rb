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

  # A slot's lock, closed once the last of its holders lets go.
  Lock = Struct.new(:closed) do
    def closed? = closed
    def close = self.closed = true
  end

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

  # The child drops its copy of the parent's share, so the slot frees as the
  # slow suite lets go of it, not when the child exits.
  def test_should_free_the_slot_in_the_child_once_the_slow_suite_lets_go_of_it
    slot = FunCi::Pipeline::Slot.new(@dir, Lock.new(false)).share
    freed = []
    launch(fork: ->(&child) { child.call.then { CHILD } }, executor: letting_go(slot, freed), slot: slot).close

    assert_equal [true], freed
  end

  private

  # A slow suite that lets go of its share of the slot, noting whether that closed the lock.
  def letting_go(slot, freed)
    lambda do |_recorder, _job_id|
      slot.release
      freed << slot.lock.closed?
    end
  end

  def launch(fork: ->(&_child) { CHILD }, executor: nil, slot: FunCi::Pipeline::InPlace.new(@dir).acquire("abc1234"))
    db_path = File.join(@dir, "test.sqlite3")
    recorder = FunCi::Persistence::DbRecorder.new(FunCi::Persistence::Database.connection(db_path))
    background = FunCi::Pipeline::BackgroundFork.new(recorder, slot, fork: fork)
    background.launch(db_path: db_path, pipeline_run_id: @run_id, job_id: @job_id, executor: executor)
  end
end
