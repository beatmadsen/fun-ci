# frozen_string_literal: true

require_relative "trigger_cli_shared"
require_relative "agent_client"

# `fun-ci why --job NAME` for a job that was recorded cancelled because its
# commit has no script for it (acceptance-tests.md, AT-13.34).
class TestAgentWhyJobUnrun < Minitest::Test
  SHA = "9e0b1d4a3f7c01e9b2d4c6f8a1b3c5d7e9f0a2b4"

  def setup
    @agent = AgentClient.open
    @agent.add_job("soak", "weekly")
  end

  def teardown = @agent.close

  REASON = "9e0b1d4 holds no .fun-ci/weekly/soak.sh"

  def test_should_say_why_a_job_didn_t_run
    record_unrun
    @agent.why("--job", "soak")

    assert_includes @agent.stdout, "It didn't run: #{REASON}; it runs again on the next commit.\n"
  end

  def test_should_carry_why_a_job_didn_t_run_in_the_json
    record_unrun
    @agent.why("--job", "soak", "--json")

    assert_includes @agent.stdout, REASON
  end

  private

  def record_unrun
    id = @agent.record_job_run("soak", SHA, JobRecording::JobRunFacts.new(status: "cancelled"))
    FunCi::Persistence::JobRecorder.new(@agent.db).keep_evidence(id, FunCi::Evidence::Document.unrun(REASON))
  end
end
