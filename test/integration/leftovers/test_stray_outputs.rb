# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/checkout_rows_kit"
require "fun_ci/leftovers/kinds/stray_outputs"
require "fun_ci/leftovers/machine"

# Raw output whose stage row or job run is gone is a leftover
# (acceptance-tests.md, AT-14.16).
class TestStrayOutputs < Minitest::Test
  include CheckoutRowsKit

  def setup = open_database
  def teardown = close_database

  def test_should_list_the_raw_output_of_a_stage_whose_row_is_gone
    raw.write(900, "output")

    assert_equal [File.join(@dir, "raw", "900.gz")], leftovers.map(&:path)
  end

  def test_should_list_a_file_under_the_state_folder_as_given_when_that_is_a_link
    raw.write(900, "output")
    link, db = open_through_a_link

    assert_equal [File.join(link, "raw", "900.gz")], kind(db, state: link).leftovers.map(&:path)
  end

  def test_should_list_the_raw_output_of_a_job_run_whose_row_is_gone
    raw_jobs.write(900, "output")

    assert_equal [File.join(@dir, "raw-jobs", "900.gz")], leftovers.map(&:path)
  end

  def test_should_not_list_raw_output_whose_row_exists
    add_run(GONE)
    add_job_run(GONE)

    assert_empty leftovers
  end

  def test_should_say_whose_row_is_gone
    raw.write(900, "output")
    raw_jobs.write(900, "output")

    assert_equal ["raw output of a stage whose row is gone", "raw output of a job run whose row is gone"],
                 leftovers.map(&:reason)
  end

  def test_should_count_the_file_s_size
    raw.write(900, "x" * 20_000)

    assert_equal File.lstat(leftovers.first.path).blocks * 512, leftovers.first.bytes
  end

  def test_should_list_nothing_without_a_database
    raw.write(900, "output")

    assert_empty kind(nil).leftovers
  end

  def test_should_remove_the_file
    raw.write(900, "output")

    assert_equal [:removed, nil], [kind.remove(leftovers.first), raw.read(900)]
  end

  def test_should_remove_the_file_of_a_job_run
    raw_jobs.write(900, "output")

    assert_equal [:removed, nil], [kind.remove(leftovers.first), raw_jobs.read(900)]
  end

  def test_should_leave_the_file_of_a_stage_whose_row_is_back
    raw.write(900, "output")
    leftover = leftovers.first
    @db.execute("INSERT INTO stage_jobs (id, stage) VALUES (900, 'fast')")

    assert_equal [:in_use, "output"], [kind.remove(leftover), raw.read(900)]
  end

  def test_should_leave_the_file_of_a_job_run_whose_row_is_back
    raw_jobs.write(900, "output")
    leftover = leftovers.first
    @db.execute("INSERT INTO job_runs (id, project_path) VALUES (900, 'x')")

    assert_equal [:in_use, "output"], [kind.remove(leftover), raw_jobs.read(900)]
  end

  private

  def leftovers = kind.leftovers

  def kind(db = @db, state: @dir)
    machine = FunCi::Leftovers::Machine.new(state_dir: state, db: db, now: NOW)
    FunCi::Leftovers::Kinds::StrayOutputs.new(machine)
  end
end
