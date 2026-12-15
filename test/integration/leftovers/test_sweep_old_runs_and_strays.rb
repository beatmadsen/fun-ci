# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/checkout_rows_kit"
require "fun_ci/leftovers/catalogue"
require "fun_ci/leftovers/sweep"

# `fun-ci prune --leftovers` removes what the dry run lists, each leftover by
# its own kind (acceptance-tests.md, AT-14.9): the old runs' removal leaves a
# stray raw output to the kind that listed it (AT-14.16, AT-14.17).
class TestSweepOldRunsAndStrays < Minitest::Test
  include CheckoutRowsKit

  KINDS = [FunCi::Leftovers::Kinds::OldRuns, FunCi::Leftovers::Kinds::StrayOutputs].freeze

  def setup
    open_database
    raw.write(900, "output of a stage whose row is gone")
    11.times { |index| add_run(@dir, commit: "c#{index}") }
  end

  def teardown = close_database

  def test_should_name_a_stray_raw_output_as_removed_beside_old_runs
    removed = sweep.removed.map(&:path)

    assert_includes removed, File.join(@dir, "raw", "900.gz")
  end

  def test_should_remove_as_many_bytes_as_the_dry_run_lists
    listed = FunCi::Leftovers::Catalogue.finding(machine, kinds: KINDS).leftovers.sum(&:bytes)

    assert_equal listed, sweep.removed.sum(&:bytes)
  end

  private

  def machine = FunCi::Leftovers::Machine.new(state_dir: @dir, db: @db, now: NOW)
  def sweep = FunCi::Leftovers::Sweep.new(machine, kinds: KINDS).remove { |step| step }
end
