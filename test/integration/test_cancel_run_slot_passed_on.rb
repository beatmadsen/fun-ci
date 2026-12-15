# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/persistence/database"
require "fun_ci/persistence/active_runs"
require "fun_ci/pipeline/run_canceller"

# The pool hands a slot out only once its lock is free, so of the unfinished
# runs that recorded a slot's lock, only the one that took it last can hold
# it. Which run took it last is the order of the takes, not of the runs: a
# run that waited for a slot may take one after a newer run did.
class TestCancelRunSlotPassedOn < Minitest::Test
  include DatabaseTestSetup

  RUN = FunCi::Persistence::PipelineRun
  SLOT = "/worktrees/slot-0.lock"

  def setup
    setup_test_db
    @signals = []
    @waited = running_run(trigger: 100)
    @newer = running_run(trigger: 200)
    RUN.store_slot_lock(@db, @newer, SLOT)
    RUN.store_slot_lock(@db, @waited, SLOT)
  end

  def teardown = teardown_test_db

  def test_should_stop_the_run_that_took_the_slot_last_though_it_is_older
    cancel(@waited)

    assert_equal [["KILL", 100]], @signals
  end

  def test_should_signal_nothing_of_a_run_whose_slot_a_later_take_passed_on
    cancel(@newer)

    assert_empty @signals
  end

  def test_should_record_cancelled_a_run_whose_slot_a_later_take_passed_on
    cancel(@newer)

    assert_equal "cancelled", RUN.find(@db, @newer)[:status]
  end

  # Recorded by a fun-ci before slot_order, it counts as the first to take its slot.
  def test_should_signal_nothing_of_a_run_without_an_order_whose_slot_a_run_with_one_took
    @db.execute("UPDATE pipeline_runs SET slot_order = NULL WHERE id = ?", [@waited])
    cancel(@waited)

    assert_empty @signals
  end

  def test_should_leave_it_to_the_lock_s_holder_between_runs_recorded_without_an_order
    @db.execute("UPDATE pipeline_runs SET slot_order = NULL")
    cancel(@newer)

    assert_equal [["KILL", 200]], @signals
  end

  private

  def running_run(trigger:)
    RUN.create(@db, commit_hash: "abc#{trigger}", branch: "main").tap do |id|
      RUN.update_status(@db, id, "running")
      RUN.store_trigger_pid(@db, id, trigger)
    end
  end

  # The slot's lock is held: by the run that took it last.
  def cancel(run_id)
    canceller = FunCi::Pipeline::RunCanceller.new(killer: ->(signal, pid) { @signals << [signal, pid] },
                                                  slot_held: ->(_lock) { true }, process_table: -> { [] })
    FunCi::Persistence::ActiveRuns.with_id(@db, run_id).each { |run| canceller.cancel(@db, run) }
  end
end
