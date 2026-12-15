# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/legacy_folders_kit"

# Removing the folder fun-ci before 2.4 kept in a repository's git directory
# takes only fun-ci's own entries: anything else stays, with the folders
# holding it, git is handed only worktrees of the repository, and no link is
# followed (acceptance-tests.md, AT-14.14).
class TestLegacyFoldersKept < Minitest::Test
  include LegacyFoldersKit

  def setup = make_traced_repository
  def teardown = remove_traced_repository

  def test_should_leave_an_entry_fun_ci_didn_t_make_with_the_folders_holding_it
    lock = write("worktrees/slot-1.lock")
    notes = write("worktrees/notes.txt")

    kind.remove_folder(@repository)

    assert_equal [true, false], [File.exist?(notes), File.exist?(lock)]
  end

  def test_should_leave_a_file_among_the_jobs_that_is_no_lock
    notes = write("jobs/notes.txt")

    kind.remove_folder(@repository)

    assert File.exist?(notes)
  end

  def test_should_never_hand_git_a_link_to_a_worktree_of_the_repository
    linked_worktree("worktrees/slot-4")
    write("worktrees/slot-4.lock")
    git = FakeLeftoverGit.new

    kind(git).remove_folder(@repository)

    assert_empty git.removals
  end

  def test_should_never_hand_git_a_folder_without_a_git_file
    folder = write("worktrees/slot-5/notes.txt").then { |notes| File.dirname(notes) }
    write("worktrees/slot-5.lock")
    git = FakeLeftoverGit.new

    kind(git).remove_folder(@repository)

    assert_equal [[], true], [git.removals, File.exist?(folder)]
  end

  def test_should_never_hand_git_a_folder_whose_git_names_another_repository
    clone = worktree("worktrees/slot-2", repository: "/elsewhere/.git")
    write("worktrees/slot-2.lock")
    git = FakeLeftoverGit.new

    kind(git).remove_folder(@repository)

    assert_equal [[], true], [git.removals, File.exist?(clone)]
  end

  def test_should_not_reach_through_a_link_among_its_folders
    elsewhere = File.join(@tmp, "elsewhere").tap { |dir| FileUtils.mkdir_p(dir) }
    lock = File.join(elsewhere, "browser.lock").tap { |path| File.write(path, "") }
    FileUtils.mkdir_p(File.join(@repository, "fun-ci"))
    File.symlink(elsewhere, File.join(@repository, "fun-ci", "jobs"))

    kind.remove_folder(@repository)

    assert File.exist?(lock)
  end

  # A bare repository holding its worktrees, one of which is named fun-ci.
  def test_should_not_list_a_checkout_at_the_old_folder_s_place
    write(".git")
    write("jobs/Gemfile.lock")

    assert_empty kind.leftovers
  end

  def test_should_leave_the_files_of_a_checkout_at_the_old_folder_s_place
    write(".git")
    lock = write("jobs/Gemfile.lock")

    kind.remove_folder(@repository)

    assert File.exist?(lock)
  end

  def test_should_leave_a_listed_folder_that_became_a_checkout
    lock = write("jobs/soak.lock")
    listed = kind.leftovers.first
    write(".git")

    assert_equal [:in_use, true], [kind.remove(listed), File.exist?(lock)]
  end

  def test_should_leave_the_files_a_link_at_the_old_folder_s_place_leads_to
    lock = File.join(@tmp, "elsewhere", "jobs", "Gemfile.lock")
    FileUtils.mkdir_p(File.dirname(lock))
    File.write(lock, "")
    File.symlink(File.join(@tmp, "elsewhere"), File.join(@repository, "fun-ci"))

    kind.remove_folder(@repository)

    assert File.exist?(lock)
  end
end
