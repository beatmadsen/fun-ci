# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/slots_beyond_pool_kit"
require "fun_ci/pipeline/worktree_pool"

# A slot beyond its repository's pool, the largest `worktree_slots` among the
# repository's checkouts, is a leftover once nobody has taken it for a day
# (acceptance-tests.md, AT-14.11). Each slot's worktree names the folder's
# repository in its .git, as git writes it. Removal: test_slots_beyond_pool_removal.rb.
class TestSlotsBeyondPool < Minitest::Test
  NO_SLOT = -> { raise "the pool found no free slot" }

  # Where the pool makes its slots; it makes none here, since each test makes them.
  PoolRoot = Struct.new(:root) do
    def check_out(*, **) = nil
  end

  include SlotsBeyondPoolKit

  def setup = make_repository_s_folder
  def teardown = remove_repository_s_folder

  def test_should_list_slot_1_of_a_pool_of_1_untaken_for_two_days
    git = checkouts_with(1)
    slot = slot(1, taken_at: TWO_DAYS_AGO)

    assert_equal [slot], leftovers(git).map(&:path)
  end

  def test_should_not_list_a_slot_taken_within_the_day
    git = checkouts_with(1)
    slot(1, taken_at: TWO_DAYS_AGO)
    taken_by_the_pool_while_a_slow_suite_waits_in(slot(0, taken_at: TWO_DAYS_AGO))

    assert_empty leftovers(git, now: Time.now)
  end

  def test_should_not_list_a_slot_untaken_for_exactly_a_day
    git = checkouts_with(1)
    slot(1, taken_at: NOW - 86_400)

    assert_empty leftovers(git)
  end

  def test_should_not_list_a_slot_in_a_folder_traced_to_no_repository
    git = checkouts_with(1)
    FileUtils.rm_rf(slot(1, taken_at: TWO_DAYS_AGO))
    File.write(File.join(@folder, "repository"), "/elsewhere/.git\n")

    assert_empty leftovers(git)
  end

  # A gone repository's folder goes whole, as Kinds::GoneRepositories decides.
  def test_should_not_list_a_slot_of_a_repository_that_is_gone
    git = checkouts_with(1)
    slot(2, taken_at: TWO_DAYS_AGO)
    FileUtils.rm_rf(@repository)

    assert_empty leftovers(git)
  end

  def test_should_never_list_a_slot_within_the_pool
    git = checkouts_with(nil)
    slot(1, taken_at: TWO_DAYS_AGO)

    assert_empty leftovers(git)
  end

  def test_should_take_the_largest_pool_among_the_checkouts
    git = checkouts_with(1, 3)
    slot(1, taken_at: TWO_DAYS_AGO)
    slot(2, taken_at: TWO_DAYS_AGO)
    slot(3, taken_at: TWO_DAYS_AGO)

    assert_equal [File.join(@folder, "worktrees", "slot-3")], leftovers(git).map(&:path)
  end

  def test_should_list_a_lock_left_without_its_worktree_at_the_lock
    git = checkouts_with(1)
    FileUtils.rm_rf(slot(1, taken_at: TWO_DAYS_AGO))

    assert_equal [File.join(@folder, "worktrees", "slot-1.lock")], leftovers(git).map(&:path)
  end

  private

  # A slow suite waiting its turn holds its slot and marks it, so the pool
  # hands the next run a slot beyond its size, and stamps that slot's lock.
  def taken_by_the_pool_while_a_slow_suite_waits_in(waiting_slot)
    held = FunCi::Pipeline::LockFile.take("#{waiting_slot}.lock")
    marked = FunCi::Pipeline::WaitingSlots.mark(waiting_slot)
    pool = FunCi::Pipeline::WorktreePool.new(PoolRoot.new(File.dirname(waiting_slot)), size: 1, waiter: NO_SLOT)
    pool.acquire("abc").release
  ensure
    [held, marked].compact.each(&:close)
  end
end
