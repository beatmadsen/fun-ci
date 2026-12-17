# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/recording_killer"
require "fun_ci/persistence/database"
require "fun_ci/persistence/active_runs"
require "fun_ci/pipeline/run_canceller"

# A run that holds no slot is alive only while its trigger's pid is still its
# trigger's: ps lists it, started by the time the run was recorded. A cancel
# signals no pid that another process may have taken since, and records the
# run cancelled all the same.
class TestCancelRunWithoutSlot < Minitest::Test
  include DatabaseTestSetup

  RUN = FunCi::Persistence::PipelineRun
  JOB = FunCi::Persistence::StageJob
  TRIGGER = 4242
  SLOW_SUITE = 4343
  SLOW_GROUP = 4444
  AGE = 600

  def setup
    setup_test_db
    @killer = RecordingKiller.new
    @run_id = RUN.create(@db, commit_hash: "abc1234", branch: "main")
    RUN.store_trigger_pid(@db, @run_id, TRIGGER)
  end

  def teardown = teardown_test_db

  def test_should_signal_nothing_when_the_trigger_pid_is_gone
    cancel(table: [])

    assert_empty @killer.sent
  end

  def test_should_record_cancelled_a_run_whose_trigger_pid_is_gone
    cancel(table: [])

    assert_equal "cancelled", RUN.find(@db, @run_id)[:status]
  end

  def test_should_signal_nothing_when_the_trigger_pid_names_a_process_started_after_the_run
    cancel(table: [trigger_started(6)])

    assert_empty @killer.sent
  end

  def test_should_record_cancelled_a_run_whose_trigger_pid_a_later_process_holds
    cancel(table: [trigger_started(6)])

    assert_equal "cancelled", RUN.find(@db, @run_id)[:status]
  end

  def test_should_stop_a_run_whose_trigger_started_before_it_was_recorded
    cancel(table: [trigger_started(-1)])

    assert_equal [["KILL", TRIGGER]], @killer.sent
  end

  # Run in place (the null SHA's run takes no slot), its foreground done and its slow suite still running.
  def test_should_stop_the_slow_suite_of_a_run_in_place_whose_foreground_is_done
    RUN.store_trigger_pid(@db, @run_id, nil)
    RUN.store_pid(@db, @run_id, SLOW_SUITE)
    JOB.store_pid(@db, JOB.create(@db, pipeline_run_id: @run_id, stage: "slow"), SLOW_GROUP)
    cancel(table: [])

    assert_equal [["KILL", SLOW_SUITE], ["KILL", -SLOW_GROUP]], @killer.sent
  end

  private

  def recorded_at = Time.iso8601(RUN.find(@db, @run_id)[:created_at])

  # The trigger's pid, held by a process that started this many seconds after the run was recorded.
  def trigger_started(seconds_after_run)
    FunCi::Evidence::ProcessTable::Row.new(pid: TRIGGER, ppid: 1, pgid: TRIGGER,
                                           seconds: AGE - seconds_after_run, command: "ruby")
  end

  def cancel(table:)
    now = recorded_at + AGE
    canceller = FunCi::Pipeline::RunCanceller.new(killer: @killer,
                                                  process_table: -> { table }, clock: -> { now })
    FunCi::Persistence::ActiveRuns.with_id(@db, @run_id).each { |run| canceller.cancel(@db, run) }
  end
end
