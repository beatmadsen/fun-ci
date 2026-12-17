# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/recording_killer"
require "fun_ci/persistence/database"
require "fun_ci/persistence/active_runs"
require "fun_ci/pipeline/run_canceller"

# A run's forked slow suite can record its stage's process group, and let the
# stage start, after the canceller has looked at the run and before it kills
# the fork. Seen on Linux: the slow stage's script outlived the cancel in a
# process group of its own (AT-1.6, AT-1.12).
class TestRunCancellerLateStages < Minitest::Test
  include DatabaseTestSetup

  RUN = FunCi::Persistence::PipelineRun
  JOB = FunCi::Persistence::StageJob
  TRIGGER = 100
  SLOW_SUITE = 200

  def setup
    setup_test_db
    @run_id = slow_suite_run
    @slow = running_stage("slow")
  end

  def teardown = teardown_test_db

  def test_should_stop_a_stage_that_started_between_the_look_and_the_kill
    looked = FunCi::Persistence::ActiveRuns.with_id(@db, @run_id).first
    canceller(on: stage_started_as_the_slow_suite_dies(500)).cancel(@db, looked)

    assert_includes @killer.sent, ["KILL", -500]
  end

  # A newer commit records the run cancelled before it kills (StalePipelineCanceller).
  def test_should_stop_a_late_stage_of_a_run_recorded_cancelled_before_the_kill
    looked = FunCi::Persistence::ActiveRuns.with_id(@db, @run_id).first
    RUN.update_status(@db, @run_id, "cancelled")
    canceller(on: stage_started_as_the_slow_suite_dies(500)).cancel(@db, looked)

    assert_includes @killer.sent, ["KILL", -500]
  end

  def test_should_signal_each_stage_group_once
    JOB.store_pid(@db, @slow, 500)
    looked = FunCi::Persistence::ActiveRuns.with_id(@db, @run_id).first
    canceller.cancel(@db, looked)

    assert_equal 1, @killer.sent.count(["KILL", -500])
  end

  def test_should_not_look_again_at_a_run_it_did_not_stop
    JOB.store_pid(@db, @slow, 500)
    looked = FunCi::Persistence::ActiveRuns.with_id(@db, @run_id).first.with(stage_groups: [])
    killer = RecordingKiller.new
    FunCi::Pipeline::RunCanceller.new(killer: killer, slot_held: ->(_lock) { false }).cancel(@db, looked)

    assert_empty killer.sent
  end

  private

  # A run whose forked slow suite runs in the slot it holds.
  def slow_suite_run
    RUN.create(@db, commit_hash: "abc1234", branch: "main", project_path: "/project").tap do |id|
      RUN.update_status(@db, id, "running")
      RUN.store_trigger_pid(@db, id, TRIGGER)
      RUN.store_pid(@db, id, SLOW_SUITE)
      RUN.store_slot_lock(@db, id, "/slot-0.lock")
    end
  end

  def running_stage(stage)
    JOB.create(@db, pipeline_run_id: @run_id, stage: stage).tap { |job| JOB.update_status(@db, job, "running") }
  end

  # on: what happens as the killer signals a target (RecordingKiller).
  def canceller(on: {})
    @killer = RecordingKiller.new(on: on)
    FunCi::Pipeline::RunCanceller.new(killer: @killer, slot_held: ->(_lock) { true }, process_table: -> { [] })
  end

  # As the killer kills the slow suite's process, that process records the
  # group of the stage it has just started.
  def stage_started_as_the_slow_suite_dies(group) = { SLOW_SUITE => -> { JOB.store_pid(@db, @slow, group) } }
end
