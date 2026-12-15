# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/leftovers/own_entries"
require "fun_ci/pipeline/worktrees"

# fun-ci's entries in its state folder are known by their exact names
# (architecture.md, State and its lifetimes); anything else in a project
# folder is the project's.
class TestOwnEntries < Minitest::Test
  REPOSITORY = "/code/app/.git"

  # The filesystem, but for one path that is gone as it is stat-ed.
  DiskLosing = Struct.new(:path) do
    def lstat(asked) = asked == path ? raise(Errno::ENOENT, asked) : File.lstat(asked)
  end

  def setup
    @state = Dir.mktmpdir("state")
    @folder = File.join(@state, "projects", FunCi::Pipeline::Worktrees.folder_name(REPOSITORY))
  end

  def teardown = FileUtils.rm_rf(@state)

  def test_should_find_a_slot_s_worktree
    slot = worktree("worktrees/slot-0", REPOSITORY)

    assert_equal [slot], entries.worktrees
  end

  def test_should_find_a_job_s_worktree_by_its_git_file
    job = worktree("jobs/nightly", REPOSITORY)

    assert_equal [job], entries.worktrees
  end

  # A clone of another repository, say, that someone made where a slot's
  # worktree would be: the project's (acceptance-tests.md, AT-14.12).
  def test_should_not_count_a_folder_whose_git_names_another_repository
    worktree("worktrees/slot-0", "/code/other/.git")

    assert_empty entries.worktrees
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
    worktree("worktrees/slot-0", REPOSITORY)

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

  def test_should_leave_out_a_project_folder_that_goes_between_the_listing_and_the_stat
    worktree("worktrees/slot-0", REPOSITORY)
    gone = FunCi::Leftovers::OwnEntries.new(@state, disk: DiskLosing.new(@folder))

    assert_empty gone.project_folders
  end

  private

  def entries = FunCi::Leftovers::OwnEntries.new(@state)
  def make(path) = File.join(@folder, path).tap { |dir| FileUtils.mkdir_p(dir) }

  # A worktree's folder whose .git file names `repository`, as git writes it.
  def worktree(path, repository)
    dir = make(path)
    File.write(File.join(dir, ".git"), "gitdir: #{repository}/worktrees/#{File.basename(dir)}\n")
    dir
  end

  def make_elsewhere = File.join(@state, "elsewhere").tap { |dir| FileUtils.mkdir_p(dir) }
end
