# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/legacy_folders_kit"

# The folder fun-ci before 2.4 kept in a repository's git directory,
# `<repository>/fun-ci/`, is a leftover, and goes entry by entry: fun-ci's
# worktrees through git, its locks under the lock-file protocol, then its
# folders once empty (acceptance-tests.md, AT-14.14). The entries that stay:
# test_legacy_folders_kept.rb.
class TestLegacyFolders < Minitest::Test
  include LegacyFoldersKit

  def setup = make_traced_repository
  def teardown = remove_traced_repository

  def test_should_list_a_folder_holding_only_locks_at_its_absolute_place
    write("worktrees/slot-0.lock")
    write("jobs/browser.lock")

    assert_equal [File.join(@repository, "fun-ci")], kind.leftovers.map(&:path)
  end

  def test_should_list_nothing_for_a_repository_that_is_missing
    write("worktrees/slot-0.lock")
    FileUtils.rm_rf(@repository)

    assert_empty kind.leftovers
  end

  # git may still list a worktree whose folder is gone, as it may the job's.
  def test_should_remove_a_worktree_through_git_then_the_locks_and_folders
    slot = worktree("worktrees/slot-0")
    write("worktrees/slot-0.lock")
    job = write("jobs/browser.lock").delete_suffix(".lock")
    git = FakeLeftoverGit.new

    remove_the_listed(git)

    removals = [[@repository, slot], [@repository, job]]
    assert_equal [removals, false], [git.removals, File.exist?(File.join(@repository, "fun-ci"))]
  end

  # No lock beside it: someone deleted it, and plain `fun-ci prune` removes it too.
  def test_should_remove_a_worktree_through_git_that_has_no_lock_beside_it
    slot = worktree("worktrees/slot-0")
    git = FakeLeftoverGit.new

    kind(git).remove_folder(@repository)

    assert_equal [[@repository, slot]], git.removals
  end

  def test_should_keep_a_lock_someone_holds_and_answer_in_use
    lock = write("worktrees/slot-0.lock")

    File.open(lock) do |held|
      held.flock(File::LOCK_EX)
      assert_equal [:in_use, true], [kind.remove_folder(@repository), File.exist?(lock)]
    end
  end
end
