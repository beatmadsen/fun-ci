# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/leftovers/prune_options"

# The arguments `fun-ci prune` takes: none, for this project's entries,
# --leftovers, for the machine's leftovers, and --dry-run, to list what either
# would remove.
class TestPruneOptions < Minitest::Test
  def test_should_take_leftovers_with_a_dry_run
    assert_equal parsed(leftovers: true, dry_run: true), parse("--dry-run", "--leftovers")
  end

  def test_should_take_no_options
    assert_equal parsed(leftovers: false, dry_run: false), parse
  end

  def test_should_take_leftovers_alone
    assert_equal parsed(leftovers: true, dry_run: false), parse("--leftovers")
  end

  def test_should_take_a_dry_run_alone
    assert_equal parsed(leftovers: false, dry_run: true), parse("--dry-run")
  end

  def test_should_take_leftovers_daily
    assert_equal parsed(leftovers: true, dry_run: false, daily: true), parse("--leftovers", "--daily")
  end

  def test_should_refuse_daily_without_leftovers
    assert_raises(FunCi::Leftovers::PruneOptions::Invalid) { parse("--daily") }
  end

  def test_should_refuse_daily_with_a_dry_run
    assert_raises(FunCi::Leftovers::PruneOptions::Invalid) { parse("--leftovers", "--daily", "--dry-run") }
  end

  def test_should_refuse_an_option_it_does_not_know
    assert_raises(FunCi::Leftovers::PruneOptions::Invalid) { parse("--leftovers", "--dry-run", "--all") }
  end

  # OptionParser's own --version would print and exit the process.
  def test_should_refuse_version_rather_than_let_option_parser_answer_it
    assert_raises(FunCi::Leftovers::PruneOptions::Invalid) { parse("--version") }
  end

  def test_should_refuse_an_argument
    assert_raises(FunCi::Leftovers::PruneOptions::Invalid) { parse("--leftovers", "--dry-run", "now") }
  end

  private

  def parse(*args) = FunCi::Leftovers::PruneOptions.parse(args)
  def parsed(daily: false, **values) = FunCi::Leftovers::PruneOptions::Parsed.new(daily: daily, **values)
end
