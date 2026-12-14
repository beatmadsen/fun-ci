# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/dead_run_kit"
require "fun_ci/persistence/read_only_database"

# A run whose trigger's process is gone and whose stage never ended is a
# leftover, and removing it records it (acceptance-tests.md, AT-14.7).
class TestDeadRuns < Minitest::Test
  include DatabaseTestSetup
  include PipelineTestHelpers
  include DeadRunKit

  def test_should_list_a_dead_run_under_its_checkout_with_its_stage
    run = run_of(GONE)
    create_stage_job(run, "fast", "running")

    assert_equal ["#{CHECKOUT}: run #{run}"], leftovers.map(&:path)
  end

  def test_should_say_which_stage_is_still_running
    create_stage_job(run_of(GONE), "fast", "running")

    assert_equal "its process is gone, fast still running", leftovers.first.reason
  end

  def test_should_say_that_a_run_began_no_stage
    run_of(GONE)

    assert_equal "its process is gone before any stage", leftovers.first.reason
  end

  def test_should_say_that_every_stage_ended_before_the_trigger_died
    run = run_of(GONE)
    create_stage_job(run, "lint", "running", "completed")

    assert_equal "its process is gone between stages", leftovers.first.reason
  end

  def test_should_list_a_run_recorded_failed_that_still_has_a_stage_running
    run = run_of(GONE)
    create_stage_job(run, "fast", "running")
    RUN.update_status(@db, run, "failed")

    assert_equal 1, leftovers.size
  end

  def test_should_take_no_bytes_of_the_disk
    run_of(GONE)

    assert_equal 0, leftovers.first.bytes
  end

  def test_should_list_nothing_of_a_run_whose_trigger_lives
    create_stage_job(run_of(LIVING), "fast", "running")

    assert_empty leftovers
  end

  def test_should_list_a_dead_run_through_a_read_only_connection
    run = run_of(GONE)
    create_stage_job(run, "fast", "running")
    reader = FunCi::Persistence::ReadOnlyDatabase.open(File.join(@dir, "test.sqlite3"))

    assert_equal ["#{CHECKOUT}: run #{run}"], leftovers(db: reader).map(&:path)
  ensure
    reader&.close
  end

  def test_should_list_nothing_without_a_database
    assert_empty leftovers(db: nil)
  end

  def test_should_leave_a_run_whose_only_unfinished_stage_is_a_slow_suite_with_a_pid
    run = run_of(GONE)
    create_stage_job(run, "slow", "running")
    RUN.store_pid(@db, run, 4003)

    assert_empty leftovers
  end

  def test_should_name_a_run_with_no_checkout_by_that
    run = RUN.create(@db, commit_hash: "abc1234", branch: "main")
    RUN.store_trigger_pid(@db, run, GONE)

    assert_equal "an unknown checkout: run #{run}", leftovers.first.path
  end

  def test_should_name_every_stage_still_going
    run = run_of(GONE)
    create_stage_job(run, "lint", "running")
    create_stage_job(run, "build")

    assert_equal "its process is gone, lint still running, build still scheduled", leftovers.first.reason
  end
end
