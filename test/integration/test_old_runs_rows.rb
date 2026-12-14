# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/checkout_rows_kit"
require "fun_ci/persistence/old_runs"
require "fun_ci/persistence/arrival"

# The final runs of a checkout beyond its newest few, deleted a commit at a
# time with the rows that hang on them (acceptance-tests.md, AT-14.17).
class TestOldRunsRows < Minitest::Test
  include CheckoutRowsKit

  def setup = open_database
  def teardown = close_database

  def test_should_delete_a_final_run_beyond_the_newest
    4.times { |index| add_run(GONE, commit: "c#{index}") }
    ids = run_ids(GONE)

    old_runs(keep: 3).delete

    assert_equal ids.drop(1), run_ids(GONE)
  end

  def test_should_delete_the_stages_and_raw_output_of_a_run_it_deletes
    first = add_run(GONE, commit: "c0").first
    3.times { |index| add_run(GONE, commit: "c#{index + 1}") }

    old_runs(keep: 3).delete

    assert_equal [3, nil], [row_count("stage_jobs"), raw.read(first)]
  end

  def test_should_keep_every_run_of_a_commit_with_a_run_among_the_newest
    add_run(GONE, commit: "c1")
    add_run(GONE, commit: "c2")
    %w[c1 c3 c4].each { |commit| add_run(GONE, commit: commit) }
    ids = run_ids(GONE)

    old_runs(keep: 3).delete

    assert_equal [ids[0], *ids.drop(2)], run_ids(GONE)
  end

  def test_should_keep_the_place_of_each_commit_that_stays
    add_run(GONE, commit: "c1")
    add_run(GONE, commit: "c2")
    %w[c1 c3 c4].each { |commit| add_run(GONE, commit: commit) }
    before = places.except("c2")

    old_runs(keep: 3).delete

    assert_equal before, places
  end

  def test_should_keep_the_newest_run_of_a_branch_the_board_shows
    add_run(GONE, branch: "old")
    4.times { |index| add_run(GONE, commit: "c#{index}") }
    ids = run_ids(GONE)

    old_runs(keep: 3).delete

    assert_equal [ids[0], *ids.drop(2)], run_ids(GONE)
  end

  def test_should_keep_an_unfinished_run
    add_run(GONE, commit: "c0", status: "running")
    4.times { |index| add_run(GONE, commit: "c#{index + 1}") }
    ids = run_ids(GONE)

    old_runs(keep: 3).delete

    assert_equal [ids[0], *ids.drop(2)], run_ids(GONE)
  end

  def test_should_keep_the_final_runs_of_a_commit_with_an_unfinished_run
    add_run(GONE, commit: "c0")
    add_run(GONE, commit: "c1")
    add_run(GONE, commit: "c0", status: "running")
    2.times { |index| add_run(GONE, commit: "c#{index + 2}") }
    ids = run_ids(GONE)

    old_runs(keep: 3).delete

    assert_equal ids, run_ids(GONE)
  end

  def test_should_delete_trunk_checks_of_commits_with_no_run_left
    add_run(GONE, commit: "c0")
    3.times { |index| add_run(GONE, commit: "c#{index + 1}") }
    %w[c0 c1].each { |commit| add_trunk_check(GONE, commit: commit) }

    old_runs(keep: 3).delete

    assert_equal ["c1"], @db.execute("SELECT commit_hash FROM trunk_checks").flatten
  end

  def test_should_delete_hidden_branches_with_no_run_left
    add_runs_of_twenty_recent_branches
    add_run(GONE, branch: "gone-branch", commit: "c0")
    3.times { |index| add_run(GONE, commit: "c#{index + 1}") }
    %w[gone-branch main].each { |branch| add_hidden_branch(GONE, branch) }

    old_runs(keep: 3).delete

    assert_equal ["main"], @db.execute("SELECT branch FROM hidden_branches").flatten
  end

  def test_should_leave_another_checkout_s_runs
    4.times { |index| add_run(GONE, commit: "c#{index}") }
    4.times { |index| add_run(OTHER, commit: "c#{index}") }

    old_runs(keep: 3).delete

    assert_equal 4, row_count("pipeline_runs", OTHER)
  end

  private

  def old_runs(keep:, batch: 100) = FunCi::Persistence::OldRuns.new(@db, GONE, keep: keep, batch: batch)

  def places
    @db.execute("SELECT commit_hash, #{FunCi::Persistence::Arrival::FIRST_RUN} FROM pipeline_runs " \
                "WHERE project_path = ? GROUP BY commit_hash ORDER BY 2", [GONE]).to_h
  end
end
