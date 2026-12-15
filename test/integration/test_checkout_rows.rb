# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/checkout_rows_kit"
require "fun_ci/persistence/checkout_rows"

# What the database and the raw output files keep of a checkout that is gone,
# deleted a hundred rows to a transaction, and only while the checkout is
# still unused (acceptance-tests.md, AT-14.15).
class TestCheckoutRows < Minitest::Test
  include CheckoutRowsKit

  A_WEEK_AGO = CheckoutRowsKit::NOW - (7 * 86_400)

  def setup = open_database
  def teardown = close_database

  def test_should_delete_a_checkout_s_rows_in_every_table
    every_kind_of_row(GONE)

    rows(GONE).delete(older_than: A_WEEK_AGO)

    assert_equal [0] * 7, all_rows(GONE)
  end

  def test_should_leave_another_checkout_s_rows
    every_kind_of_row(GONE)
    every_kind_of_row(OTHER)

    rows(GONE).delete(older_than: A_WEEK_AGO)

    assert_equal [1, 2, 1, 1, 1, 1, 1], all_rows(OTHER)
  end

  def test_should_delete_the_raw_output_of_its_stages_and_job_runs
    stage = add_run(GONE).first
    job = add_job_run(GONE)

    rows(GONE).delete(older_than: A_WEEK_AGO)

    assert_equal [nil, nil], [raw.read(stage), raw_jobs.read(job)]
  end

  def test_should_leave_the_raw_output_of_another_checkout
    other = add_run(OTHER).first
    add_run(GONE)

    rows(GONE).delete(older_than: A_WEEK_AGO)

    assert_equal "stage output", raw.read(other)
  end

  def test_should_answer_that_it_removed_them
    add_run(GONE)

    assert_equal :removed, rows(GONE).delete(older_than: A_WEEK_AGO)
  end

  def test_should_take_two_transactions_for_a_hundred_and_one_rows
    101.times { add_trunk_check(GONE) }
    left = []

    rows(GONE).delete(older_than: A_WEEK_AGO) { left << row_count("trunk_checks", GONE) }

    assert_equal [1], left
  end

  def test_should_take_a_hundred_rows_at_most_to_a_transaction_across_tables
    @db.transaction do
      60.times { add_job_run(GONE) }
      60.times { add_trunk_check(GONE) }
    end
    left = []

    rows(GONE).delete(older_than: A_WEEK_AGO) { left << (row_count("job_runs") + row_count("trunk_checks")) }

    assert_equal [20], left
  end

  def test_should_delete_nothing_while_a_run_is_unfinished
    add_run(GONE)
    add_run(GONE, status: "running")

    outcome = rows(GONE).delete(older_than: A_WEEK_AGO)

    assert_equal [:in_use, 2], [outcome, row_count("pipeline_runs", GONE)]
  end

  def test_should_delete_nothing_while_a_job_run_is_unfinished
    add_job_run(GONE, status: "scheduled")

    outcome = rows(GONE).delete(older_than: A_WEEK_AGO)

    assert_equal [:in_use, 1], [outcome, row_count("job_runs", GONE)]
  end

  def test_should_delete_nothing_when_its_newest_row_is_from_the_last_week
    add_trunk_check(GONE)
    add_run(GONE, at: YESTERDAY)

    outcome = rows(GONE).delete(older_than: A_WEEK_AGO)

    assert_equal [:in_use, 1], [outcome, row_count("trunk_checks", GONE)]
  end

  def test_should_delete_nothing_when_its_newest_row_is_exactly_as_old_as_the_limit
    add_run(GONE, at: A_WEEK_AGO)

    assert_equal :in_use, rows(GONE).delete(older_than: A_WEEK_AGO)
  end

  def test_should_stop_when_a_run_appears_between_transactions
    101.times { add_trunk_check(GONE) }

    outcome = rows(GONE).delete(older_than: A_WEEK_AGO) { add_run(GONE, status: "running") }

    assert_equal [:in_use, 1, 1], [outcome, row_count("trunk_checks", GONE), row_count("pipeline_runs", GONE)]
  end

  def test_should_leave_rows_written_meanwhile_once_the_rows_it_started_with_are_gone
    3.times { add_trunk_check(GONE) }

    rows(GONE, batch: 2).delete(older_than: A_WEEK_AGO) { add_trunk_check(GONE) }

    assert_equal 1, row_count("trunk_checks", GONE)
  end

  def test_should_answer_that_it_removed_them_when_rows_written_meanwhile_are_left
    3.times { add_trunk_check(GONE) }

    assert_equal :removed, rows(GONE, batch: 2).delete(older_than: A_WEEK_AGO) { add_trunk_check(GONE) }
  end

  private

  def rows(path, batch: 100) = FunCi::Persistence::CheckoutRows.new(@db, path, batch: batch)

  # Runs, stages, trunk checks, trunk fetch claims, job runs, hidden branches and hidden jobs.
  def all_rows(path)
    stages = @db.get_first_value("SELECT COUNT(*) FROM stage_jobs WHERE pipeline_run_id IN " \
                                 "(SELECT id FROM pipeline_runs WHERE project_path = ?)", [path])
    others = %w[trunk_checks trunk_fetches job_runs hidden_branches hidden_jobs].map { |table| row_count(table, path) }
    [row_count("pipeline_runs", path), stages, *others]
  end
end
