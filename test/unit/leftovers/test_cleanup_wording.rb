# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/leftovers/cleanup_wording"

# How fun-ci says how the last daily cleanup went (acceptance-tests.md,
# AT-14.4, AT-14.19): the dry run's last line, and the warning a background
# trigger prints when it finds the cleanup due again after one that went wrong.
class TestCleanupWording < Minitest::Test
  Sweeps = FunCi::Persistence::LeftoverSweeps
  CLAIMED = Time.new(2026, 12, 14, 9, 12)
  CLEAN = Sweeps::Tally.new(removed: 3 * 1024 * 1024, errors: 0, error: nil)
  DENIED = "Couldn't remove raw/7.gz: denied"
  TWO_ERRORS = Sweeps::Tally.new(removed: 0, errors: 2, error: DENIED)

  # A stand-in for LeftoverSweeps: whether a cleanup is due, and the last one.
  StubSweeps = Struct.new(:due, :last) do
    def due?(_now) = due
  end

  def test_should_say_none_yet_when_no_cleanup_was_claimed
    assert_equal "Last daily cleanup: none yet", wording.line(nil)
  end

  def test_should_say_when_the_last_cleanup_finished_and_the_bytes_it_removed
    assert_equal "Last daily cleanup: 2026-12-14 09:13, removed 3.0M", wording.line(finished(CLEAN))
  end

  def test_should_say_how_many_errors_it_kept_and_the_first
    assert_equal "Last daily cleanup: 2026-12-14 09:13, removed 0B, 2 errors, the first: #{DENIED}",
                 wording.line(finished(TWO_ERRORS))
  end

  def test_should_say_one_error_as_one
    one = TWO_ERRORS.with(errors: 1)

    assert_equal "Last daily cleanup: 2026-12-14 09:13, removed 0B, 1 error: Couldn't remove raw/7.gz: denied",
                 wording.line(finished(one))
  end

  def test_should_say_a_cleanup_claimed_and_not_finished
    assert_equal "Last daily cleanup: claimed 2026-12-14 09:12, not finished", wording.line(unfinished)
  end

  def test_should_warn_when_due_again_after_a_cleanup_that_kept_errors
    assert_equal "fun-ci: the last daily cleanup kept 2 errors, the first: Couldn't remove raw/7.gz: denied",
                 wording.warning(StubSweeps.new(true, finished(TWO_ERRORS)), CLAIMED)
  end

  def test_should_warn_when_due_again_after_a_cleanup_that_did_not_finish
    assert_equal "fun-ci: the last daily cleanup, claimed 2026-12-14 09:12, didn't finish",
                 wording.warning(StubSweeps.new(true, unfinished), CLAIMED)
  end

  def test_should_not_warn_within_the_day
    assert_nil wording.warning(StubSweeps.new(false, finished(TWO_ERRORS)), CLAIMED)
  end

  def test_should_not_warn_after_a_clean_cleanup
    assert_nil wording.warning(StubSweeps.new(true, finished(CLEAN)), CLAIMED)
  end

  def test_should_not_warn_before_the_first_cleanup
    assert_nil wording.warning(StubSweeps.new(true, nil), CLAIMED)
  end

  private

  def wording = FunCi::Leftovers::CleanupWording
  def finished(tally) = Sweeps::Last.new(claimed_at: CLAIMED, finished_at: CLAIMED + 60, tally: tally)
  def unfinished = Sweeps::Last.new(claimed_at: CLAIMED, finished_at: nil, tally: nil)
end
