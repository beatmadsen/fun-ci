# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/slots_beyond_pool_kit"

# A slot beyond the pool goes under its lock: its worktree through git, then
# the lock and the waiting mark, and only while nobody has taken it for a day
# (acceptance-tests.md, AT-14.11).
class TestSlotsBeyondPoolRemoval < Minitest::Test
  include SlotsBeyondPoolKit

  def setup = make_repository_s_folder
  def teardown = remove_repository_s_folder

  def test_should_remove_the_worktree_through_git_and_then_the_lock
    git = checkouts_with(1)
    slot = slot(1, taken_at: TWO_DAYS_AGO)
    FunCi::Pipeline::WaitingSlots.mark(slot).close
    kind = kind(git)

    answer = kind.remove(kind.leftovers.first)

    removed = [answer, git.removals, File.exist?("#{slot}.lock"), File.exist?(mark(slot))]
    assert_equal [:removed, [[@repository, slot]], false, false], removed
  end

  def test_should_keep_a_slot_taken_after_the_listing
    git = checkouts_with(1)
    slot = slot(1, taken_at: TWO_DAYS_AGO)
    kind = kind(git)
    listed = kind.leftovers.first
    File.utime(NOW - 3600, NOW - 3600, "#{slot}.lock")

    assert_equal [:in_use, true], [kind.remove(listed), File.exist?(slot)]
  end
end
