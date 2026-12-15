# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/checkout_rows_kit"
require "fun_ci/leftovers/kinds/old_runs"
require "fun_ci/leftovers/machine"

# A checkout keeps the evidence of its newest 50 runs and the raw output of
# its newest 10, wherever it is marked pruned (acceptance-tests.md, AT-14.17).
class TestOldRunsRetention < Minitest::Test
  include CheckoutRowsKit

  def setup = open_database
  def teardown = close_database

  def test_should_count_the_raw_output_past_the_newest_ten_runs_in_its_size
    stages = runs(@dir, 11)
    raw_file = File.join(File.realpath(@dir), "raw", "#{stages.first}.gz")

    assert_equal File.lstat(raw_file).blocks * 512, leftovers(keep: 1000).first.bytes
  end

  def test_should_list_the_evidence_of_stages_past_the_newest_fifty_runs
    runs(@dir, 51)
    @db.execute("UPDATE stage_jobs SET evidence = '{}' WHERE id = 1")

    assert_includes leftovers(keep: 1000).first.reason, "evidence of 1 stage past the newest 50 runs"
  end

  def test_should_list_a_stage_marked_pruned_that_still_holds_evidence
    runs(@dir, 51)
    @db.execute("UPDATE stage_jobs SET evidence = '{}', pruned = 1 WHERE id = 1")

    assert_includes leftovers(keep: 1000).first.reason, "evidence of 1 stage past the newest 50 runs"
  end

  def test_should_list_stages_that_hold_only_a_kept_output_tail_or_failures
    runs(@dir, 52)
    @db.execute("UPDATE stage_jobs SET output_tail = 'x' WHERE id = 1")
    @db.execute("UPDATE stage_jobs SET failures = '[]' WHERE id = 2")

    assert_includes leftovers(keep: 1000).first.reason, "evidence of 2 stages past the newest 50 runs"
  end

  def test_should_drop_the_evidence_of_a_stage_marked_pruned
    runs(@dir, 51)
    @db.execute("UPDATE stage_jobs SET evidence = '{}', pruned = 1 WHERE id = 1")

    kind(keep: 1000).remove(leftovers(keep: 1000).first)

    assert_equal 0, kept_evidence
  end

  def test_should_list_the_raw_output_past_the_newest_ten_runs
    runs(@dir, 12)

    assert_includes leftovers(keep: 1000).first.reason, "raw output of 2 stages past the newest 10 runs"
  end

  def test_should_drop_the_evidence_of_stages_past_the_newest_fifty_runs
    runs(@dir, 51)
    @db.execute("UPDATE stage_jobs SET evidence = '{}'")

    kind(keep: 1000).remove(leftovers(keep: 1000).first)

    assert_equal [1, 50], [pruned_stages, kept_evidence]
  end

  def test_should_delete_the_raw_output_past_the_newest_ten_runs
    stages = runs(@dir, 11)

    kind(keep: 1000).remove(leftovers(keep: 1000).first)

    assert_equal [nil, "stage output"], [raw.read(stages.first), raw.read(stages.last)]
  end

  def test_should_leave_a_raw_output_whose_stage_row_is_gone
    runs(@dir, 11)
    raw.write(900, "output of a stage whose row is gone")

    kind(keep: 1000).remove(leftovers(keep: 1000).first)

    assert_equal "output of a stage whose row is gone", raw.read(900)
  end

  private

  # `count` runs of distinct commits, c<from> on; answers their stage ids.
  def runs(path, count, from: 0)
    @db.transaction { Array.new(count) { |index| add_run(path, commit: "c#{from + index}").first } }
  end

  def kept_evidence = @db.get_first_value("SELECT COUNT(*) FROM stage_jobs WHERE evidence IS NOT NULL")
  def pruned_stages = @db.get_first_value("SELECT COUNT(*) FROM stage_jobs WHERE pruned = 1")
  def leftovers(keep: 1000) = kind(keep: keep).leftovers

  def kind(keep: 1000)
    machine = FunCi::Leftovers::Machine.new(state_dir: @dir, db: @db, now: NOW)
    FunCi::Leftovers::Kinds::OldRuns.new(machine, keep: keep)
  end
end
