# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/probe_suite"

# A test run forks as many workers as PARALLEL_WORKERS says, as Rails names
# it. fun-ci's slow stage here runs its test lanes on a quarter of the cores
# (.fun-ci/slow.sh), so the next commit's fast stage, beside them, keeps to
# its budget.
class TestParallelWorkers < Minitest::Test
  def test_should_fork_as_many_workers_as_parallel_workers_says
    output, status = ProbeSuite.capture("assert_equal 2, Minitest.parallel_executor.size",
                                        env: { "PARALLEL_WORKERS" => "2" })

    assert_predicate status, :success?, output
  end
end
