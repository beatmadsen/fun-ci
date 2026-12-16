# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/agent/job_events"

# Between two looks at a job run, only what changed since the first is said:
# a run still waiting its turn says nothing more, and one already running
# says only that it ended (acceptance-tests.md, AT-13.23, AT-13.28).
class TestJobEvents < Minitest::Test
  TIMES = FunCi::Agent::JobEvents::JobTimes.new(claimed: "2026-12-16T07:00:00Z", started: "2026-12-16T08:00:00Z",
                                                ended: nil)
  WAITING = FunCi::Agent::JobEvents::JobState.new(id: 4, job: "soak", cadence: "weekly", sha: "9e0b1d4",
                                                  branch: "main", state: "scheduled", seconds: nil,
                                                  starts_at: "2026-12-16T08:00:00Z", times: TIMES)
  RUNNING = WAITING.with(state: "running", starts_at: nil)
  FAILED = RUNNING.with(state: "failed", seconds: 12.0, times: TIMES.with(ended: "2026-12-16T08:00:12Z"))

  def test_should_say_nothing_of_a_run_still_waiting_its_turn
    assert_empty FunCi::Agent::JobEvents.between({ 4 => WAITING }, { 4 => WAITING })
  end

  def test_should_say_only_that_a_run_already_running_ended
    assert_equal %w[job_finished], names(FunCi::Agent::JobEvents.between({ 4 => RUNNING }, { 4 => FAILED }))
  end

  private

  def names(events) = events.map { |event| event[:event] }
end
