# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/dead_run_kit"

# Removing a dead run's leftover records the run (acceptance-tests.md, AT-14.7).
class TestDeadRunsRemoval < Minitest::Test
  include DatabaseTestSetup
  include PipelineTestHelpers
  include DeadRunKit

  def test_should_record_the_stage_failed_when_removing_a_dead_run
    fast = create_stage_job(run_of(GONE), "fast", "running")
    kind.remove(leftovers.first)

    assert_equal "failed", STAGE.find(@db, fast)[:status]
  end

  def test_should_settle_the_run_when_removing_a_dead_run
    run = run_of(GONE)
    create_stage_job(run, "fast", "running")
    kind.remove(leftovers.first)

    assert_equal "failed", RUN.find(@db, run)[:status]
  end

  def test_should_record_a_run_that_began_no_stage_cancelled_when_removing_it
    run = run_of(GONE)
    kind.remove(leftovers.first)

    assert_equal "cancelled", RUN.find(@db, run)[:status]
  end

  def test_should_answer_removed_when_removing_a_dead_run
    create_stage_job(run_of(GONE), "fast", "running")

    assert_equal :removed, kind.remove(leftovers.first)
  end

  def test_should_answer_in_use_when_the_run_has_ended_meanwhile
    run = run_of(GONE)
    fast = create_stage_job(run, "fast", "running")
    listed = leftovers.first
    STAGE.update_status(@db, fast, "failed")
    RUN.update_status(@db, run, "failed")

    assert_equal :in_use, kind.remove(listed)
  end
end
