# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/persistence/database"
require "fun_ci/persistence/active_runs"

# The runs on a branch that have not finished, with the processes that would
# have to be stopped to cancel them, and recording a run as cancelled.
class TestActiveRuns < Minitest::Test
  include DatabaseTestSetup

  RUN = FunCi::Persistence::PipelineRun
  JOB = FunCi::Persistence::StageJob
  BRANCH = FunCi::Persistence::Branch
  PROJECT = "/project"

  def setup = setup_test_db
  def teardown = teardown_test_db

  def test_should_know_the_trigger_and_slow_suite_processes_of_a_running_run
    running_run

    assert_equal [100, 200], active.first.processes
  end

  def test_should_know_the_process_group_of_each_stage_still_running
    running_run

    assert_equal [300], active.first.stage_groups
  end

  def test_should_tell_a_run_in_a_slot_alive_by_the_slot_s_lock
    RUN.store_slot_lock(@db, running_run, "/worktrees/slot-0.lock")

    assert_equal FunCi::Persistence::SlotLiveness.new(lock: "/worktrees/slot-0.lock"), active.first.liveness
  end

  def test_should_tell_a_run_waiting_for_a_slot_alive_by_its_trigger
    run_id = RUN.create(@db, commit_hash: "abc1234", branch: "main", project_path: PROJECT)
    RUN.store_trigger_pid(@db, run_id, 100)
    recorded_at = Time.iso8601(RUN.find(@db, run_id)[:created_at])

    assert_equal FunCi::Persistence::TriggerLiveness.new(trigger_pid: 100, created_at: recorded_at),
                 active.first.liveness
  end

  def test_should_count_a_run_waiting_for_a_slot_as_active
    RUN.store_trigger_pid(@db, RUN.create(@db, commit_hash: "abc1234", branch: "main", project_path: PROJECT), 100)

    assert_equal [[100]], active.map(&:processes)
  end

  def test_should_leave_out_finished_runs
    run_id = running_run
    RUN.update_status(@db, run_id, "failed")

    assert_empty active
  end

  def test_should_find_an_unfinished_run_by_its_id
    run_id = running_run

    assert_equal [run_id], FunCi::Persistence::ActiveRuns.with_id(@db, run_id).map(&:id)
  end

  def test_should_find_nothing_for_a_finished_run_s_id
    run_id = running_run
    RUN.update_status(@db, run_id, "completed")

    assert_empty FunCi::Persistence::ActiveRuns.with_id(@db, run_id)
  end

  def test_should_record_the_run_cancelled
    run_id = running_run
    FunCi::Persistence::ActiveRuns.cancelled(@db, active.first)

    assert_equal "cancelled", RUN.find(@db, run_id)[:status]
  end

  def test_should_record_its_unfinished_stages_cancelled_and_leave_finished_ones
    run_id = running_run
    FunCi::Persistence::ActiveRuns.cancelled(@db, active.first)

    assert_equal %w[completed cancelled], job_statuses(run_id)
  end

  private

  def cancellable(branch: BRANCH.new(project: PROJECT, name: "main"), new_commit: "fff0000",
                  waited_before: "2026-09-27T12:00:00Z")
    FunCi::Persistence::ActiveRuns.cancel_stale(@db, branch, new_commit: new_commit, waited_before: waited_before)
  end

  def active = cancellable

  def job_statuses(run_id)
    @db.execute("SELECT status FROM stage_jobs WHERE pipeline_run_id = ? ORDER BY id", [run_id]).flatten
  end

  # Lint finished; fast is running in process group 300.
  def running_run
    run_id = RUN.create(@db, commit_hash: "abc1234", branch: "main", project_path: PROJECT)
    RUN.update_status(@db, run_id, "running")
    RUN.store_trigger_pid(@db, run_id, 100)
    RUN.store_pid(@db, run_id, 200)
    stage(run_id, "lint", 250, "running", "completed")
    stage(run_id, "fast", 300, "running")
    run_id
  end

  def stage(run_id, name, pid, *statuses)
    job_id = JOB.create(@db, pipeline_run_id: run_id, stage: name)
    JOB.store_pid(@db, job_id, pid)
    statuses.each { |status| JOB.update_status(@db, job_id, status) }
  end
end
