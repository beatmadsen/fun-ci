# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/leftovers/listing"
require "fun_ci/leftovers/leftover"
require "fun_ci/leftovers/finding"
require "fun_ci/leftovers/kinds/branch_turns"

# What `fun-ci prune --leftovers --dry-run` prints (acceptance-tests.md,
# AT-14.4): a line per leftover, the total, and the worktrees kept as caches.
class TestLeftoverListing < Minitest::Test
  STATE = "/home/someone/.local/state/fun-ci"
  SLOT = "#{STATE}/projects/app-0123456789ab/worktrees/slot-0".freeze

  def test_should_write_a_leftover_as_its_size_place_and_reason
    lines = listing([leftover("#{STATE}/stages/123-abc", 4096)]).lines

    assert_equal "4.0K  stages/123-abc  its process is gone", lines.first
  end

  def test_should_align_the_sizes_on_the_right
    lines = listing([leftover("#{STATE}/stages/123-abc", 0)]).lines

    assert_equal "  0B  stages/123-abc  its process is gone", lines.first
  end

  def test_should_keep_a_place_outside_the_state_folder_absolute
    lines = listing([leftover("/code/app/.git/fun-ci", 0)]).lines

    assert_equal "  0B  /code/app/.git/fun-ci  its process is gone", lines.first
  end

  def test_should_total_the_sizes
    lines = listing([leftover("#{STATE}/stages/1-a", 4096), leftover("#{STATE}/stages/2-b", 4096)]).lines

    assert_includes lines, "Total: 8.0K"
  end

  def test_should_say_no_leftovers_when_there_are_none
    assert_equal ["No leftovers.", "Kept: 1 worktree in use as a cache"], listing([]).lines
  end

  def test_should_count_the_worktrees_no_leftover_takes_as_kept
    lines = listing([], ["#{STATE}/projects/app-0123456789ab/jobs/nightly", SLOT]).lines

    assert_includes lines, "Kept: 2 worktrees in use as caches"
  end

  def test_should_not_count_a_worktree_listed_as_a_leftover_as_kept
    lines = listing([leftover(SLOT, 0)]).lines

    assert_includes lines, "Kept: 0 worktrees in use as caches"
  end

  def test_should_not_count_a_worktree_inside_a_leftover_as_kept
    lines = listing([leftover("#{STATE}/projects/app-0123456789ab", 0)]).lines

    assert_includes lines, "Kept: 0 worktrees in use as caches"
  end

  def test_should_count_a_worktree_beside_a_leftover_of_a_longer_name_as_kept
    lines = listing([leftover("#{SLOT}0", 0)]).lines

    assert_includes lines, "Kept: 1 worktree in use as a cache"
  end

  def test_should_say_which_kind_it_could_not_list_and_why
    failure = FunCi::Leftovers::ListingFailure.new(kind: FunCi::Leftovers::Kinds::BranchTurns,
                                                   error: RuntimeError.new("locked"))
    lines = FunCi::Leftovers::Listing.new(STATE, finding([], [failure]), [SLOT]).lines

    assert_includes lines, "Couldn't list the leftovers of kind BranchTurns: locked"
  end

  private

  def listing(leftovers, worktrees = [SLOT]) = FunCi::Leftovers::Listing.new(STATE, finding(leftovers, []), worktrees)
  def finding(leftovers, failures) = FunCi::Leftovers::Finding.new(leftovers: leftovers, failures: failures)

  def leftover(path, bytes)
    FunCi::Leftovers::Leftover.new(kind: nil, path: path, reason: "its process is gone", bytes: bytes)
  end
end
