# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/pipeline/worktree_pool"
require "fun_ci/pipeline/worktree_prune"

# Pruning while a remover takes a slot's lock file away and a run takes the
# slot again through a new one (architecture.md, the lock-file protocol),
# against real lock files and a stand-in for git.
class TestWorktreePruneTakenAgain < Minitest::Test
  LOCK_FILE = FunCi::Pipeline::LockFile

  FakeWorktrees = Struct.new(:root) do
    def jobs_root = File.join(File.dirname(root), "jobs")
    def legacy_dir = File.join(File.dirname(root, 2), "git", "fun-ci")
    def check_out(path, _sha, **) = FileUtils.mkdir_p(path)
    def prune; end
  end

  def setup
    @base = Dir.mktmpdir("worktrees")
    @worktrees = FakeWorktrees.new(File.join(@base, "fun-ci", "worktrees"))
    pool.acquire("abc1234").release
  end

  def teardown
    @run&.release
    FileUtils.rm_rf(@base)
  end

  # Between prune opening slot-0's lock and locking it.
  def test_should_refuse_when_a_run_took_the_slot_again_through_a_new_lock_file
    prune = FunCi::Pipeline::WorktreePrune.new(@worktrees, open: taken_again_first)

    assert_raises(FunCi::Pipeline::WorktreePrune::Busy) { prune.run }
  end

  private

  def pool = FunCi::Pipeline::WorktreePool.new(@worktrees, size: 1, waiter: -> { flunk "slot-0 was taken" })

  # Opens as prune does; the first time, the slot is then removed and taken again.
  def taken_again_first
    opens = [method(:opened_then_taken_again)]
    ->(path) { (opens.shift || LOCK_FILE::OPEN).call(path) }
  end

  def opened_then_taken_again(path)
    file = LOCK_FILE::OPEN.call(path)
    LOCK_FILE.remove_if_free(path) { FileUtils.rm_rf(path.delete_suffix(".lock")) }
    @run = pool.acquire("abc1234")
    file
  end
end
