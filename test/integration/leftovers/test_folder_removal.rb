# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/project_folder_fixture"
require "fun_ci/leftovers/folder_removal"

# Removing a project folder takes fun-ci's entries in it, each under its lock,
# then the folder; an entry fun-ci didn't make stays, and so do the folders
# holding it (acceptance-tests.md, AT-14.10, AT-14.13).
class TestFolderRemoval < Minitest::Test
  LONG_AGO = Time.new(2026, 1, 1)
  TURN = "0123456789abcdef"
  TICKET = "00000000000000000007-00000000000000000042.lock"

  def setup
    @state = Dir.mktmpdir("state")
    @folder = ProjectFolderFixture.new(@state, File.join(@state, "code", "app", ".git"))
  end

  def teardown = FileUtils.rm_rf(@state)

  def test_should_remove_fun_ci_s_entries_and_the_folder
    every_kind_of_entry

    assert_equal [:removed, false], [removal, File.exist?(@folder.path)]
  end

  def test_should_leave_a_link_of_the_project_s_and_the_folders_holding_it
    every_kind_of_entry
    @folder.file("jobs/thinker.lock", changed: LONG_AGO)
    link = @folder.link("jobs/thinker", @state)
    removal

    assert File.symlink?(link)
  end

  def test_should_keep_the_entry_of_a_held_lock_and_answer_in_use
    every_kind_of_entry

    File.open(@folder.within("worktrees/slot-0.lock")) do |lock|
      lock.flock(File::LOCK_EX)
      assert_equal [:in_use, true], [removal, File.exist?(@folder.within("worktrees/slot-0"))]
    end
  end

  def test_should_remove_an_idle_branch_s_turn_files
    turn_files
    FunCi::Leftovers::FolderRemoval.new(@folder.path).remove

    refute_path_exists @folder.within("slow/#{TURN}.lock")
  end

  def test_should_keep_a_branch_s_turn_files_while_a_ticket_is_held
    turn_files
    ticket = FunCi::Pipeline::LockFile.take(@folder.within("slow/#{TURN}/#{TICKET}"))
    FunCi::Leftovers::FolderRemoval.new(@folder.path).remove

    assert_path_exists @folder.within("slow/#{TURN}.lock")
  ensure
    ticket&.close
  end

  private

  def turn_files
    @folder.record(changed: LONG_AGO)
    @folder.file("slow/#{TURN}.lock", changed: LONG_AGO)
    @folder.folder("slow/#{TURN}", changed: LONG_AGO)
  end

  def every_kind_of_entry
    @folder.record(changed: LONG_AGO)
    slot_entries
    @folder.worktree("jobs/nightly")
    @folder.file("jobs/nightly.lock", changed: LONG_AGO)
    @folder.worktree("jobs/weekly")
    @folder.file("slow/#{TURN}.lock", changed: LONG_AGO)
    @folder.folder("slow/#{TURN}", changed: LONG_AGO)
  end

  # Slot 0's worktree and lock, slot 1's lock alone and slot 2's waiting
  # mark alone.
  def slot_entries
    @folder.worktree("worktrees/slot-0")
    @folder.file("worktrees/slot-0.lock", changed: LONG_AGO)
    @folder.file("worktrees/slot-1.lock", changed: LONG_AGO)
    @folder.file("worktrees/waiting/slot-2.lock", changed: LONG_AGO)
  end

  def removal = FunCi::Leftovers::FolderRemoval.new(@folder.path).remove
end
