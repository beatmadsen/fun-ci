# frozen_string_literal: true

require_relative "../test_helper"
require "yaml"

# GitHub now and then finds no runner for the Gems workflow's macOS arm64 job
# and cancels it, and `rake release` needs a Gems run that succeeded. So a
# failed Gems run's failed jobs are run again, on the verdict of
# script/runner_shortage.rb alone.
class TestRerunStarvedWorkflow < Minitest::Test
  WORKFLOW = File.expand_path("../../.github/workflows/rerun-starved.yml", __dir__)
  GEMS = File.expand_path("../../.github/workflows/gems.yml", __dir__)
  RERUN = 'gh run rerun "$RUN" --failed'

  def test_should_look_at_the_gems_workflow_s_runs_by_its_name
    assert_equal [YAML.safe_load_file(GEMS).fetch("name")], triggers.dig("workflow_run", "workflows")
  end

  def test_should_look_at_a_run_once_it_has_ended
    assert_equal ["completed"], triggers.dig("workflow_run", "types")
  end

  def test_should_take_a_run_s_id_when_started_by_hand
    assert triggers.dig("workflow_dispatch", "inputs", "run", "required")
  end

  def test_should_start_for_a_run_that_failed_or_one_named_by_hand
    assert_equal "github.event_name == 'workflow_dispatch' || github.event.workflow_run.conclusion == 'failure'",
                 job.fetch("if")
  end

  def test_should_ask_the_script_whether_the_run_lacked_a_runner
    assert_equal 'ruby script/runner_shortage.rb "$RUN" | tee -a "$GITHUB_OUTPUT"', step("shortage").fetch("run")
  end

  def test_should_run_the_failed_jobs_again_only_on_the_script_s_verdict
    assert_equal(["steps.shortage.outputs.rerun == 'true'"], reruns.map { |step| step["if"] })
  end

  def test_should_run_nothing_else_again
    assert_equal [RERUN], commands.grep(/gh run|gh api|gh workflow/)
  end

  def test_should_let_its_token_run_jobs_again_and_read_their_annotations
    assert_equal({ "actions" => "write", "checks" => "read", "contents" => "read" }, workflow.fetch("permissions"))
  end

  private

  # YAML 1.1 reads the key `on` as true.
  def workflow = YAML.safe_load_file(WORKFLOW)
  def triggers = workflow.fetch(true)
  def job = workflow.dig("jobs", "rerun")
  def steps = job.fetch("steps")
  def step(id) = steps.find { |candidate| candidate["id"] == id }
  def commands = steps.filter_map { |candidate| candidate["run"] }
  def reruns = steps.select { |candidate| candidate["run"] == RERUN }
end
