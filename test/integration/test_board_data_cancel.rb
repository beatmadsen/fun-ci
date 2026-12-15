# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/console/board_data"
require "fun_ci/persistence/database"

# AT-1.12: cancelling from the console stops the run's processes, through the
# same RunCanceller a newer commit uses, and records it cancelled.
class TestBoardDataCancel < Minitest::Test
  include DatabaseTestSetup

  RUN = FunCi::Persistence::PipelineRun
  JOB = FunCi::Persistence::StageJob
  # The run's trigger, which started an hour before it; a run holding no slot is alive while it lives.
  TRIGGER = FunCi::Evidence::ProcessTable::Row.new(pid: 100, ppid: 1, pgid: 100, seconds: 3600, command: "ruby")

  def setup
    setup_test_db
    @signals = []
  end

  def teardown = teardown_test_db

  def test_should_stop_the_processes_of_the_run_it_cancels
    cancel(running_run)

    assert_equal [["KILL", 100]], @signals
  end

  def test_should_record_the_run_it_cancels_as_cancelled
    run_id = running_run
    cancel(run_id)

    assert_equal "cancelled", RUN.find(@db, run_id)[:status]
  end

  # On macOS a group left with only zombies, such as a stage's leader not yet reaped, answers EPERM.
  def test_should_record_cancelled_a_run_whose_stage_group_has_only_zombies_left
    run_id = running_run
    JOB.store_pid(@db, JOB.create(@db, pipeline_run_id: run_id, stage: "fast"), 300)
    cancel(run_id, refused: -300)

    assert_equal "cancelled", RUN.find(@db, run_id)[:status]
  end

  def test_should_leave_a_finished_run_alone
    run_id = running_run
    RUN.update_status(@db, run_id, "completed")
    cancel(run_id)

    assert_empty @signals
  end

  private

  def running_run
    RUN.create(@db, commit_hash: "abc1234", branch: "main").tap do |id|
      RUN.update_status(@db, id, "running")
      RUN.store_trigger_pid(@db, id, 100)
    end
  end

  def cancel(run_id, refused: nil)
    seams = FunCi::Console::BoardSeams.new(run_canceller: canceller(refused))
    FunCi::Console::BoardData.new(@db, seams: seams).cancel_run(run_id)
  end

  def canceller(refused)
    FunCi::Pipeline::RunCanceller.new(killer: lambda do |signal, pid|
      @signals << [signal, pid]
      raise Errno::EPERM if pid == refused
    end, process_table: -> { [TRIGGER] })
  end
end
