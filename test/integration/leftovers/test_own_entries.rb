# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/leftovers/own_entries"

# fun-ci's entries in its state folder are known by their exact names
# (architecture.md, State and its lifetimes); anything else in a project
# folder is the project's.
class TestOwnEntries < Minitest::Test
  def setup
    @state = Dir.mktmpdir("state")
    @folder = File.join(@state, "projects", "app-0123456789ab")
  end

  def teardown = FileUtils.rm_rf(@state)

  def test_should_find_a_slot_s_worktree
    slot = make("worktrees/slot-0")

    assert_equal [slot], entries.worktrees
  end

  def test_should_find_a_job_s_worktree_by_its_git_file
    job = make("jobs/nightly")
    File.write(File.join(job, ".git"), "gitdir: /code/app/.git/worktrees/nightly\n")

    assert_equal [job], entries.worktrees
  end

  def test_should_not_take_a_folder_in_jobs_without_a_git_file_for_a_worktree
    make("jobs/notes")

    assert_empty entries.worktrees
  end

  def test_should_not_take_a_link_beside_the_slots_for_a_worktree
    FileUtils.mkdir_p(File.join(@folder, "worktrees"))
    File.symlink(make_elsewhere, File.join(@folder, "worktrees", "slot-1"))

    assert_empty entries.worktrees
  end

  def test_should_not_look_in_a_folder_not_named_for_a_repository
    @folder = File.join(@state, "projects", "notes")
    make("worktrees/slot-0")

    assert_empty entries.worktrees
  end

  def test_should_take_a_ticket_being_made_as_fun_ci_s
    queue = make("slow/0123456789abcdef")
    FileUtils.touch(File.join(queue, "00000000000000000007-00000000000000000042.lock.4711.new"))

    assert_equal 1, entries.tickets(queue).size
  end

  def test_should_not_take_another_file_in_a_queue_for_a_ticket
    queue = make("slow/0123456789abcdef")
    FileUtils.touch(File.join(queue, "notes.lock"))

    assert_empty entries.tickets(queue)
  end

  private

  def entries = FunCi::Leftovers::OwnEntries.new(@state)
  def make(path) = File.join(@folder, path).tap { |dir| FileUtils.mkdir_p(dir) }
  def make_elsewhere = File.join(@state, "elsewhere").tap { |dir| FileUtils.mkdir_p(dir) }
end
