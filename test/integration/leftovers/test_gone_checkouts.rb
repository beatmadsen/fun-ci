# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/checkout_rows_kit"
require "fun_ci/leftovers/kinds/gone_checkouts"
require "fun_ci/leftovers/machine"

# A checkout that is gone and unused for a week is a leftover with all its
# rows (acceptance-tests.md, AT-14.15).
class TestGoneCheckouts < Minitest::Test
  include CheckoutRowsKit

  UNMOUNTED = "/Volumes/away-disk/checkout"

  def setup = open_database
  def teardown = close_database

  def test_should_list_a_checkout_gone_for_a_week_once
    add_run(GONE, stages: 2)
    add_run(GONE)

    assert_equal [GONE], leftovers.map(&:path)
  end

  def test_should_say_since_when_it_was_unused_and_what_rows_it_has
    @db.transaction { 1234.times { add_run(GONE, at: Time.utc(2026, 11, 12, 8), stages: 0) } }
    add_job_run(GONE, at: Time.utc(2026, 11, 11))
    add_trunk_check(GONE, at: Time.utc(2026, 11, 10))

    assert_equal "gone since 2026-11-12: 1,234 runs, 1 job run, 1 trunk check", leftovers.first.reason
  end

  def test_should_say_it_is_gone_when_it_has_no_run_job_run_or_trunk_check
    add_hidden_rows(GONE)

    assert_equal "gone: 1 hidden branch, 1 hidden job", leftovers.first.reason
  end

  def test_should_count_the_raw_output_of_its_stages_and_job_runs_in_its_size
    add_run(GONE, stages: 2)
    add_job_run(GONE)

    assert_equal on_disk(Dir.glob(File.join(@dir, "raw*", "*.gz"))), leftovers.first.bytes
  end

  def test_should_not_list_a_checkout_that_exists
    add_run(@dir)

    assert_empty leftovers
  end

  def test_should_not_list_a_checkout_under_a_mount_root
    add_run(UNMOUNTED)

    assert_empty leftovers
  end

  def test_should_not_list_a_checkout_whose_newest_run_is_from_yesterday
    add_run(GONE)
    add_run(GONE, at: YESTERDAY)

    assert_empty leftovers
  end

  def test_should_not_list_a_checkout_with_a_run_not_final
    add_run(GONE, status: "running")

    assert_empty leftovers
  end

  def test_should_not_list_a_checkout_with_a_job_run_not_final
    add_job_run(GONE, status: "running")

    assert_empty leftovers
  end

  def test_should_list_a_checkout_that_only_one_table_names
    add_trunk_fetch(GONE)
    add_job_run(OTHER)

    assert_equal [GONE, OTHER], leftovers.map(&:path)
  end

  def test_should_list_nothing_without_a_database
    assert_empty kind(nil).leftovers
  end

  def test_should_remove_every_row_of_the_checkout
    add_run(GONE)
    add_job_run(GONE)
    leftover = leftovers.first

    assert_equal [:removed, 0, 0], [kind.remove(leftover), row_count("pipeline_runs"), row_count("job_runs")]
  end

  def test_should_leave_a_checkout_that_came_back
    path = File.join(@dir, "came-back")
    add_run(path)
    leftover = leftovers.first
    Dir.mkdir(path)

    assert_equal [:in_use, 1], [kind.remove(leftover), row_count("pipeline_runs")]
  end

  def test_should_leave_a_checkout_that_was_used_since_it_was_listed
    add_run(GONE)
    leftover = leftovers.first
    add_run(GONE, at: YESTERDAY)

    assert_equal [:in_use, 2], [kind.remove(leftover), row_count("pipeline_runs")]
  end

  private

  def on_disk(files) = files.sum { |file| File.lstat(file).blocks * 512 }
  def leftovers = kind.leftovers

  def kind(db = @db)
    machine = FunCi::Leftovers::Machine.new(state_dir: @dir, db: db, now: NOW)
    FunCi::Leftovers::Kinds::GoneCheckouts.new(machine)
  end
end
