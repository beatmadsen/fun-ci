# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/checkout_rows_kit"
require "fun_ci/persistence/old_runs"

# Old runs go a transaction of at most a batch of rows at a time, a commit's
# newest run first (acceptance-tests.md, AT-14.17).
class TestOldRunsBatches < Minitest::Test
  include CheckoutRowsKit

  def setup = open_database
  def teardown = close_database

  def test_should_take_whole_runs_to_a_transaction_within_its_row_limit
    5.times { |index| add_run(GONE, commit: "c#{index}", stages: 2) }
    left = []

    old_runs(keep: 1, batch: 6).delete { left << row_count("pipeline_runs", GONE) }

    assert_equal [3, 1], left
  end

  def test_should_delete_a_commit_s_runs_newest_first_so_it_keeps_its_place_until_the_last
    4.times { add_run(GONE, commit: "c0") }
    add_run(GONE, commit: "c1")
    first = run_ids(GONE).first
    left = []

    old_runs(keep: 1, batch: 1).delete { left << run_ids(GONE).include?(first) }

    assert_equal [true, true, true, false], left
  end

  def test_should_take_trunk_checks_and_hidden_branches_to_a_transaction_within_its_row_limit
    add_runs_of_twenty_recent_branches
    add_run(GONE, branch: "gone-branch", commit: "c0")
    add_run(GONE, commit: "c1")
    add_orphans_of_a_gone_commit
    left = []

    old_runs(keep: 1, batch: 4).delete { left << [row_count("trunk_checks"), row_count("hidden_branches")] }

    assert_equal [[3, 2], [0, 1], [0, 0]], left
  end

  def test_should_count_a_transaction_that_deletes_only_trunk_checks_and_hidden_branches
    add_runs_of_twenty_recent_branches
    add_run(GONE, branch: "gone-branch", commit: "c0")
    add_run(GONE, commit: "c1")
    add_orphans_of_a_gone_commit(trunk_checks: 2)
    left = []

    old_runs(keep: 1).delete { left << [row_count("trunk_checks"), row_count("hidden_branches")] }

    assert_equal [[2, 2], [0, 0]], left
  end

  def test_should_stop_deleting_a_commit_that_gets_a_new_run_between_transactions
    3.times { add_run(GONE, commit: "c0") }
    add_run(GONE, commit: "c1")

    old_runs(keep: 1, batch: 1).delete { add_run(GONE, commit: "c0") if row_count("pipeline_runs", GONE) == 3 }

    assert_equal 4, row_count("pipeline_runs", GONE)
  end

  def test_should_leave_runs_that_go_only_after_it_started_for_the_next_time
    add_run(GONE, commit: "c0", stages: 0)
    add_run(GONE, commit: "c1", stages: 0)

    old_runs(keep: 1, batch: 1).delete { add_run(GONE, commit: "late", stages: 0) }

    assert_equal %w[c1 late], commits(GONE)
  end

  private

  def commits(path)
    @db.execute("SELECT commit_hash FROM pipeline_runs WHERE project_path = ? ORDER BY id", [path]).flatten
  end

  def old_runs(keep:, batch: 100) = FunCi::Persistence::OldRuns.new(@db, GONE, keep: keep, batch: batch)
end
