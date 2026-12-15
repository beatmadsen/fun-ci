# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/legacy_folders_kit"
require "fun_ci/leftovers/size"

# The folder fun-ci before 2.4 kept in a repository's git directory is listed
# while removing it would take something of fun-ci's, sized by fun-ci's
# entries alone, and says how many of the project's stay (acceptance-tests.md,
# AT-14.14).
class TestLegacyFoldersListing < Minitest::Test
  include LegacyFoldersKit

  def setup = make_traced_repository
  def teardown = remove_traced_repository

  def test_should_not_list_a_folder_holding_only_an_entry_fun_ci_didn_t_make
    write("notes.txt")

    assert_empty kind.leftovers
  end

  def test_should_not_list_a_folder_whose_folders_hold_only_entries_fun_ci_didn_t_make
    write("notes.txt")
    write("jobs/readme/notes.txt")

    assert_empty kind.leftovers
  end

  def test_should_list_an_empty_folder
    FileUtils.mkdir_p(File.join(@repository, "fun-ci"))

    assert_equal [File.join(@repository, "fun-ci")], kind.leftovers.map(&:path)
  end

  def test_should_remove_an_empty_folder
    FileUtils.mkdir_p(File.join(@repository, "fun-ci"))

    remove_the_listed(FakeLeftoverGit.new)

    refute File.exist?(File.join(@repository, "fun-ci"))
  end

  def test_should_list_a_folder_holding_an_empty_folder_of_fun_ci_s_beside_an_entry_fun_ci_didn_t_make
    write("notes.txt")
    FileUtils.mkdir_p(File.join(@repository, "fun-ci", "jobs"))

    assert_equal [File.join(@repository, "fun-ci")], kind.leftovers.map(&:path)
  end

  def test_should_list_a_folder_holding_only_a_worktree_with_no_lock_beside_it
    worktree("worktrees/slot-0")

    assert_equal [File.join(@repository, "fun-ci")], kind.leftovers.map(&:path)
  end

  def test_should_make_no_lock_while_listing_a_worktree_with_none_beside_it
    worktree("worktrees/slot-0")
    kind.leftovers

    refute_path_exists File.join(@repository, "fun-ci", "worktrees", "slot-0.lock")
  end

  def test_should_count_a_worktree_with_no_lock_beside_it_in_its_size
    slot = worktree("worktrees/slot-0")

    assert_equal FunCi::Leftovers::Size.of(slot), kind.leftovers.first.bytes
  end

  def test_should_not_list_a_folder_holding_only_a_worktree_of_another_repository
    worktree("worktrees/slot-0", repository: File.join(@tmp, "other", ".git"))

    assert_empty kind.leftovers
  end

  def test_should_count_only_fun_ci_s_entries_in_its_size
    File.write(write("notes.txt"), "n" * 10_000)
    lock = write("worktrees/slot-0.lock")
    File.write(lock, "4711")
    slot = worktree("worktrees/slot-0")

    expected = FunCi::Leftovers::Size.of(lock) + FunCi::Leftovers::Size.of(slot)
    assert_equal expected, kind.leftovers.first.bytes
  end

  def test_should_say_how_many_entries_of_the_project_s_stay
    write("notes.txt")
    write("worktrees/slot-0.lock")

    assert_equal "the folder of fun-ci before 2.4, which nothing uses; 1 entry of the project's stays",
                 kind.leftovers.first.reason
  end
end
