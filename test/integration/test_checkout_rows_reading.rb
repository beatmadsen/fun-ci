# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/checkout_rows_kit"
require "fun_ci/persistence/checkout_rows"

# What the database and the raw output files keep of a checkout, as the dry
# run reads it (acceptance-tests.md, AT-14.15).
class TestCheckoutRowsReading < Minitest::Test
  include CheckoutRowsKit

  def setup = open_database
  def teardown = close_database

  def test_should_count_each_kind_of_row
    every_kind_of_row(GONE)

    assert_equal({ "run" => 1, "job run" => 1, "trunk check" => 1, "trunk fetch claim" => 1,
                   "hidden branch" => 1, "hidden job" => 1 }, rows(GONE).counts)
  end

  def test_should_not_count_a_kind_it_has_no_rows_of
    add_run(GONE)

    assert_equal({ "run" => 1 }, rows(GONE).counts)
  end

  def test_should_name_its_newest_run_job_run_or_trunk_check
    add_run(GONE, at: LONG_AGO)
    add_trunk_check(GONE, at: LONG_AGO + 3600)
    add_job_run(GONE, at: LONG_AGO - 3600)

    assert_equal LONG_AGO + 3600, rows(GONE).newest
  end

  def test_should_name_no_newest_row_of_a_checkout_with_no_run
    add_hidden_rows(GONE)

    assert_nil rows(GONE).newest
  end

  def test_should_list_the_raw_files_of_its_stages_and_job_runs
    stage = add_run(GONE).first
    job = add_job_run(GONE)
    add_run(OTHER)

    folder = File.realpath(@dir)
    expected = [File.join(folder, "raw", "#{stage}.gz"), File.join(folder, "raw-jobs", "#{job}.gz")]
    assert_equal expected, rows(GONE).raw_paths
  end

  private

  def rows(path) = FunCi::Persistence::CheckoutRows.new(@db, path)
end
