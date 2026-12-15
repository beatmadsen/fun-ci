# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/forking_trigger_kit"

# The run names the slow suite's forked child while it runs, and no process
# once it has ended, since its pid may then be handed out again.
class TestTriggerForkNames < Minitest::Test
  include ForkingTriggerKit

  def test_the_run_names_the_forked_child_while_its_slow_suite_runs
    release = run_pipeline_held
    recorded = with_db { |db| run_pid(db) }
    release.close

    assert_equal @children.first.pid, recorded
  end

  def test_the_run_names_no_process_once_its_forked_slow_suite_has_ended
    run_pipeline
    @children.each(&:join)

    assert_nil(with_db { |db| run_pid(db) })
  end

  private

  def run_pid(db) = FunCi::Persistence::PipelineRun.find_by_commit(db, "abc1234").first[:pid]
end
