# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/checker_kit"

# A fetch the checker starts is one its caller can always release: it is in
# the Pending the caller holds, and the checker passes the release on.
class TestTrunkCheckerRelease < Minitest::Test
  include CheckerKit

  # Fetches due, whose last fetch can't be read.
  class UnreadableFetches
    def claim(now:, interval:) = interval && now
    def last = raise(IOError, "database is locked")
  end

  # So a fetch begun is always in the Pending a caller holds.
  def test_should_start_no_fetch_when_the_last_fetch_cannot_be_read
    fetch = FakeFetch.new
    checker = checker(Config.new(trunk: nil, trunk_fetch: 300), fetch)
    assert_raises(IOError) { checker.start("abc1234", UnreadableFetches.new) { |_| nil } }

    assert_nil fetch.started
  end

  def test_should_release_the_fetch_it_started
    fetch = FakeFetch.new
    checker = checker(Config.new(trunk: nil, trunk_fetch: 300), fetch)
    checker.release(checker.start("abc1234", Fetches.new(due: true)) { |_| nil })

    assert_equal :started, fetch.released
  end
end
