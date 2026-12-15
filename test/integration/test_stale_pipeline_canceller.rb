# frozen_string_literal: true

require_relative "../test_helper"
require "stringio"
require "fun_ci/pipeline/stale_pipeline_canceller"
require "fun_ci/persistence/database"
require "fun_ci/persistence/stage_job"

# A new commit on a branch cancels the runs still going for older ones. How
# a run's processes are stopped is RunCanceller's.
class TestStalePipelineCanceller < Minitest::Test
  include DatabaseTestSetup

  RUN = FunCi::Persistence::PipelineRun
  STAGE = FunCi::Persistence::StageJob
  # The runs' trigger, which started an hour before them; a run holding no slot is alive while it lives.
  TRIGGER = FunCi::Evidence::ProcessTable::Row.new(pid: 100, ppid: 1, pgid: 100, seconds: 3600, command: "ruby")

  def setup
    setup_test_db
    @stdout = StringIO.new
    @signals = []
  end

  def teardown = teardown_test_db

  def test_should_stop_every_unfinished_run_on_the_branch
    active_run("abc1234")
    active_run("bcd2345")
    cancel

    assert_equal [["KILL", 100], ["KILL", 100]], @signals
  end

  def test_should_record_a_stopped_run_cancelled
    run_id = active_run("abc1234")
    cancel

    assert_equal "cancelled", RUN.find(@db, run_id)[:status]
  end

  def test_should_say_which_run_it_cancelled_for_which_commit
    active_run("abc1234")
    cancel

    assert_equal "Cancelled stale pipeline for abc1234. Starting fresh for def5678.\n", @stdout.string
  end

  def test_should_leave_runs_on_other_branches_alone
    active_run("abc1234", branch: "feature")
    cancel

    assert_empty @signals
  end

  def test_should_leave_finished_runs_alone
    RUN.update_status(@db, active_run("abc1234"), "completed")
    cancel

    assert_empty @signals
  end

  def test_should_leave_alone_a_run_an_agent_waited_on_in_the_last_ten_seconds
    RUN.mark_waited(@db, active_run("abc1234"), (Time.now - 5).utc.iso8601)
    cancel

    assert_empty @signals
  end

  def test_should_stop_a_run_nobody_has_waited_on_for_over_ten_seconds
    RUN.mark_waited(@db, active_run("abc1234"), (Time.now - 60).utc.iso8601)
    cancel

    assert_equal [["KILL", 100]], @signals
  end

  def test_should_leave_alone_a_run_of_the_new_commit
    active_run("def5678")
    cancel

    assert_empty @signals
  end

  # Its slow suite finishes, and the newer commit's waits its turn (acceptance-tests.md, AT-9.19).
  def test_should_leave_alone_a_run_whose_slow_suite_is_running
    run_id = active_run("abc1234")
    STAGE.update_status(@db, STAGE.create(@db, pipeline_run_id: run_id, stage: "slow"), "running")
    cancel

    assert_empty @signals
  end

  # Recorded first, so a slow suite whose turn comes between the two never starts (StageJob.started_in_turn?).
  def test_should_record_a_run_cancelled_before_signalling_any_of_its_processes
    run_id = active_run("abc1234")
    status_when_signalled = nil
    cancel(killer: ->(_signal, _pid) { status_when_signalled ||= RUN.find(@db, run_id)[:status] })

    assert_equal "cancelled", status_when_signalled
  end

  def test_should_stop_a_run_whose_slow_suite_waits_its_turn
    STAGE.create(@db, pipeline_run_id: active_run("abc1234"), stage: "slow")
    cancel

    assert_equal [["KILL", 100]], @signals
  end

  # The new commit is one run again: a commit that arrived after it is not older (AT-9.20).
  def test_should_leave_alone_a_run_of_a_commit_that_arrived_after_the_one_run_again
    RUN.update_status(@db, active_run("def5678"), "cancelled")
    active_run("abc1234")
    cancel

    assert_empty @signals
  end

  private

  def active_run(sha, branch: "main")
    RUN.create(@db, commit_hash: sha, branch: branch, project_path: "/project").tap do |id|
      RUN.update_status(@db, id, "running")
      RUN.store_trigger_pid(@db, id, 100)
    end
  end

  def cancel(killer: ->(signal, pid) { @signals << [signal, pid] })
    canceller = FunCi::Pipeline::RunCanceller.new(killer: killer, process_table: -> { [TRIGGER] })
    main = FunCi::Persistence::Branch.new(project: "/project", name: "main")
    FunCi::Pipeline::StalePipelineCanceller.new(db: @db, branch: main, stdout: @stdout, run_canceller: canceller)
                                           .cancel(new_commit_hash: "def5678")
  end
end
