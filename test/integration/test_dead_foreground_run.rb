# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/persistence/database"
require "fun_ci/pipeline/run_canceller"

# A run whose trigger's process is gone is recorded, its unfinished stages
# failed and the run settled, or cancelled when no stage had begun
# (acceptance-tests.md, AT-14.7). Nothing recorded these runs before, so a
# stage stayed `running` for weeks.
class TestDeadForegroundRun < Minitest::Test
  include DatabaseTestSetup
  include PipelineTestHelpers

  RUN = FunCi::Persistence::PipelineRun
  STAGE = FunCi::Persistence::StageJob
  TRIGGER = 4242
  GONE = ->(_signal, _pid) { raise Errno::ESRCH }
  LIVING = ->(_signal, _pid) {}

  def setup = setup_test_db
  def teardown = teardown_test_db

  def test_should_record_a_dead_trigger_s_running_stage_failed
    fast = running_stage("fast")
    record_dead(GONE)

    assert_equal "failed", STAGE.find(@db, fast)[:status]
  end

  def test_should_cancel_a_run_whose_trigger_died_before_any_stage
    run = run_of(TRIGGER)
    record_dead(GONE)

    assert_equal "cancelled", RUN.find(@db, run)[:status]
  end

  def test_should_cancel_a_run_whose_trigger_died_between_stages
    run = run_of(TRIGGER)
    create_stage_job(run, "lint", "running", "completed")
    create_stage_job(run, "build", "running", "completed")
    record_dead(GONE)

    assert_equal "cancelled", RUN.find(@db, run)[:status]
  end

  def test_should_leave_a_run_whose_slow_suite_runs_on_after_its_trigger_exited
    run = run_of(TRIGGER)
    create_stage_job(run, "slow", "running")
    RUN.store_pid(@db, run, TRIGGER + 1)
    record_dead(->(_signal, pid) { raise Errno::ESRCH if pid == TRIGGER })

    assert_equal "running", RUN.find(@db, run)[:status]
  end

  def test_should_leave_a_run_whose_trigger_lives
    fast = running_stage("fast")
    record_dead(LIVING)

    assert_equal "running", STAGE.find(@db, fast)[:status]
  end

  def test_should_count_a_pid_a_newer_process_took_as_died
    fast = running_stage("fast")
    age_run(7200)
    record_dead(LIVING, table: [process_row(seconds: 3600)])

    assert_equal "failed", STAGE.find(@db, fast)[:status]
  end

  def test_should_leave_a_stage_that_finished_after_the_run_was_read
    fast = running_stage("fast")
    read = FunCi::Persistence::UnfinishedRuns.with_trigger(@db)
    STAGE.update_status(@db, fast, "completed")
    FunCi::Persistence::UnfinishedRuns.died(@db, read.first)

    assert_equal "completed", STAGE.find(@db, fast)[:status]
  end

  private

  def run_of(pid)
    run = create_pipeline_run("abc1234", "main", "running")
    RUN.store_trigger_pid(@db, run, pid)
    run
  end

  def running_stage(stage)
    run = run_of(TRIGGER)
    create_stage_job(run, stage, "running")
  end

  def age_run(seconds)
    created = (Time.now.utc - seconds).iso8601
    @db.execute("UPDATE pipeline_runs SET created_at = ?", [created])
  end

  def process_row(seconds:)
    FunCi::Evidence::ProcessTable::Row.new(pid: TRIGGER, ppid: 1, pgid: TRIGGER, seconds: seconds, command: "ruby")
  end

  def record_dead(killer, table: [])
    FunCi::Pipeline::RunCanceller.new(killer: killer, process_table: -> { table }).record_dead(@db)
  end
end
