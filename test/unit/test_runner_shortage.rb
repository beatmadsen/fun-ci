# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../../script/runner_shortage"

# Whether a failed workflow run is run again: only when each of its jobs that
# didn't succeed is one GitHub found no runner for, and at most twice.
class TestRunnerShortage < Minitest::Test
  NO_RUNNER = { "annotation_level" => "failure",
                "message" => "The job was not acquired by Runner of type hosted even after multiple attempts" }.freeze
  CAPACITY = { "annotation_level" => "notice",
               "message" => "Due to capacity constraints, jobs targeting macOS arm64 runners may experience " \
                            "longer queue times." }.freeze
  EXIT_CODE = { "annotation_level" => "failure", "message" => "Process completed with exit code 1." }.freeze

  BUILT = { "name" => "plain", "conclusion" => "success", "annotations" => [] }.freeze
  STARVED = { "name" => "platform (arm64-darwin)", "conclusion" => "cancelled",
              "annotations" => [NO_RUNNER, CAPACITY] }.freeze
  LEFT_OUT = { "name" => "musl-smoke", "conclusion" => "skipped", "annotations" => [] }.freeze
  BROKEN = { "name" => "crate-msrv", "conclusion" => "failure", "annotations" => [EXIT_CODE] }.freeze
  STOPPED = { "name" => "platform (x86_64-darwin)", "conclusion" => "cancelled", "annotations" => [] }.freeze

  def test_should_run_again_a_run_whose_one_job_short_of_success_got_no_runner
    assert RunnerShortage.rerun?(1, [BUILT, STARVED])
  end

  def test_should_run_again_a_run_with_a_job_skipped_beside_the_one_without_a_runner
    assert RunnerShortage.rerun?(1, [BUILT, STARVED, LEFT_OUT])
  end

  def test_should_leave_a_run_with_a_job_that_failed_on_its_own
    refute RunnerShortage.rerun?(1, [BUILT, BROKEN])
  end

  def test_should_leave_a_run_with_a_job_that_failed_on_its_own_beside_one_without_a_runner
    refute RunnerShortage.rerun?(1, [STARVED, BROKEN])
  end

  def test_should_leave_a_run_with_a_job_somebody_cancelled
    refute RunnerShortage.rerun?(1, [BUILT, STOPPED])
  end

  def test_should_leave_a_run_whose_jobs_all_succeeded
    refute RunnerShortage.rerun?(1, [BUILT])
  end

  def test_should_run_a_second_attempt_again
    assert RunnerShortage.rerun?(2, [BUILT, STARVED])
  end

  def test_should_leave_a_third_attempt_as_it_ended
    refute RunnerShortage.rerun?(3, [BUILT, STARVED])
  end

  def test_should_say_the_verdict_as_a_github_step_output
    assert_equal "rerun=true\n", RunnerShortage.output(true)
  end
end
