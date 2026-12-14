# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/leftovers/removal"
require "fun_ci/leftovers/leftover"
require "fun_ci/leftovers/wording"

# What `fun-ci prune --leftovers` prints for each leftover as it goes
# (acceptance-tests.md, AT-14.9): the dry run's line once it is removed, and
# otherwise why it stays.
class TestLeftoverRemovalLines < Minitest::Test
  STATE = "/home/someone/.local/state/fun-ci"
  WORDING = FunCi::Leftovers::Wording.new(STATE)
  LEFTOVER = FunCi::Leftovers::Leftover.new(kind: nil, path: "#{STATE}/stages/123-abc", reason: "its process is gone",
                                            bytes: 4096)

  def test_should_print_the_dry_run_s_line_for_a_leftover_removed
    assert_equal "4.0K  stages/123-abc  its process is gone", line(:removed)
  end

  def test_should_name_a_leftover_skipped_in_use
    assert_equal "Skipped, in use: stages/123-abc", line(:in_use)
  end

  def test_should_say_why_a_leftover_could_not_be_removed
    assert_equal "Couldn't remove stages/123-abc: Permission denied", line(RuntimeError.new("Permission denied"))
  end

  private

  def line(answer) = FunCi::Leftovers::Removal.new(leftover: LEFTOVER, answer: answer).line(WORDING)
end
