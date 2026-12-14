# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/pipeline/dead_triggers"
require "fun_ci/persistence/unfinished_runs"

# A pid a newer process took is told by the process table, for a run older
# than an hour only (acceptance-tests.md, AT-14.7).
class TestDeadTriggers < Minitest::Test
  NOW = Time.at(1_800_000_000)
  PID = 4242
  HOUR = 3600
  SLACK = 60
  LIVING = ->(_pid) { true }
  DeadTriggers = FunCi::Pipeline::DeadTriggers

  def test_should_count_a_pid_a_newer_process_took_as_gone_for_a_run_older_than_an_hour
    run = run_recorded(HOUR + 1)

    assert_equal [run], among([run], started_after_run: 600)
  end

  def test_should_leave_a_run_of_exactly_an_hour
    run = run_recorded(HOUR)

    assert_empty among([run], started_after_run: 600)
  end

  def test_should_leave_a_run_of_under_an_hour_whose_pid_a_newer_process_holds
    run = run_recorded(HOUR - 1)

    assert_empty among([run], started_after_run: 10)
  end

  def test_should_leave_an_old_run_whose_pid_the_process_table_does_not_list
    assert_empty DeadTriggers.new(alive: LIVING, process_table: -> { [] }).among([run_recorded(7200)], NOW)
  end

  def test_should_leave_an_old_run_whose_pid_names_the_process_that_started_before_it
    run = run_recorded(7200)

    assert_empty among([run], started_after_run: -5)
  end

  def test_should_leave_a_run_whose_pid_started_within_the_slack_of_its_recording
    run = run_recorded(7200)

    assert_empty among([run], started_after_run: SLACK)
  end

  def test_should_count_a_pid_that_is_not_running_as_gone_for_a_young_run
    run = run_recorded(5)

    assert_equal [run], DeadTriggers.new(alive: ->(_pid) { false }, process_table: -> { [] }).among([run], NOW)
  end

  private

  def run_recorded(seconds_ago)
    FunCi::Persistence::UnfinishedRun.new(id: 1, trigger_pid: PID, project_path: "/work/shop",
                                          created_at: NOW - seconds_ago, stages: [], stage_count: 0)
  end

  def among(runs, started_after_run:)
    started = runs.first.created_at + started_after_run
    row = FunCi::Evidence::ProcessTable::Row.new(pid: PID, ppid: 1, pgid: PID, seconds: NOW - started, command: "ruby")
    DeadTriggers.new(alive: LIVING, process_table: -> { [row] }).among(runs, NOW)
  end
end
