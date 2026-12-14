# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/checkout_rows_kit"
require "fun_ci/leftovers/kinds/old_runs"
require "fun_ci/leftovers/machine"

# A checkout keeps its newest runs and the runs its board shows
# (acceptance-tests.md, AT-14.17).
class TestOldRuns < Minitest::Test
  include CheckoutRowsKit

  def setup = open_database
  def teardown = close_database

  def test_should_list_a_checkout_with_a_run_beyond_the_newest
    runs(@dir, 4)

    assert_equal ["#{@dir}: old runs"], leftovers.map(&:path)
  end

  def test_should_say_what_would_go
    runs(@dir, 4)
    add_trunk_check(@dir, commit: "c0")

    assert_equal "1 old run, 1 trunk check", leftovers.first.reason
  end

  def test_should_not_list_a_checkout_with_no_more_runs_than_it_keeps
    runs(@dir, 3)

    assert_empty leftovers
  end

  def test_should_not_list_a_checkout_that_is_gone_and_unused_for_a_week
    runs(GONE, 4)

    assert_empty leftovers
  end

  def test_should_list_a_checkout_that_is_gone_but_was_used_yesterday
    runs(GONE, 3)
    add_run(GONE, commit: "c3", at: YESTERDAY)

    assert_equal ["#{GONE}: old runs"], leftovers.map(&:path)
  end

  def test_should_not_list_stages_past_the_newest_fifty_runs_that_hold_nothing
    stages = runs(@dir, 51)
    raw.delete(stages)

    assert_empty leftovers(keep: 1000)
  end

  def test_should_list_nothing_without_a_database
    runs(@dir, 4)

    assert_empty kind(nil).leftovers
  end

  def test_should_remove_the_old_runs
    runs(@dir, 4)

    assert_equal [:removed, 3], [kind.remove(leftovers.first), row_count("pipeline_runs")]
  end

  def test_should_count_the_raw_output_of_the_stages_that_would_go_in_its_size
    stage = add_run(@dir, commit: "c0").first
    runs(@dir, 3, from: 1)

    assert_equal File.lstat(File.join(File.realpath(@dir), "raw", "#{stage}.gz")).blocks * 512, leftovers.first.bytes
  end

  def test_should_count_a_stage_whose_run_goes_and_whose_raw_output_is_past_the_newest_ten_once
    runs(@dir, 12)
    files = Dir.glob(File.join(File.realpath(@dir), "raw", "*.gz"))

    assert_equal 9 * File.lstat(files.first).blocks * 512, leftovers.first.bytes
  end

  private

  # `count` runs of distinct commits, c<from> on; answers their stage ids.
  def runs(path, count, from: 0)
    @db.transaction { Array.new(count) { |index| add_run(path, commit: "c#{from + index}").first } }
  end

  def leftovers(keep: 3) = kind(keep: keep).leftovers

  def kind(db = @db, keep: 3)
    machine = FunCi::Leftovers::Machine.new(state_dir: @dir, db: db, now: NOW)
    FunCi::Leftovers::Kinds::OldRuns.new(machine, keep: keep)
  end
end
