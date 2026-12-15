# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/dead_run_kit"

# The dry run reads the database as the fun-ci that last ran left it, never
# migrated (acceptance-tests.md, AT-14.4): one of fun-ci 2.5 has no
# pipeline_runs.slot_order, and its dead runs are listed all the same.
class TestDeadRunsOldDatabase < Minitest::Test
  include DatabaseTestSetup
  include PipelineTestHelpers
  include DeadRunKit

  def test_should_list_a_dead_run_in_a_database_without_the_order_of_slot_takes
    @db.execute("ALTER TABLE pipeline_runs DROP COLUMN slot_order")
    run = run_of(GONE)
    create_stage_job(run, "fast", "running")

    assert_equal ["#{CHECKOUT}: run #{run}"], leftovers.map(&:path)
  end
end
