# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/git_project"
require "fun_ci/pipeline/worktrees"

# A slot's worktree left half removed (git's removal stopped by a read-only
# folder, or killed) is no worktree git can check out in: its .git file is
# gone, or names an entry git dropped. The next run handed the slot makes it
# again, as cold as a slot made the first time. So does one git refuses to
# check out in, as a git that died leaves one with its index locked.
class TestWorktreesRemade < Minitest::Test
  def setup
    @project = GitProject.create
    @project.write("value.txt", "first\n")
    @sha = @project.commit("first")
    @worktrees = FunCi::Pipeline::Worktrees.new(@project.dir)
  end

  def teardown
    FileUtils.chmod_R("u+w", @worktrees.folder) if File.exist?(@worktrees.folder)
    FileUtils.rm_rf(@worktrees.folder)
    @project.remove
  end

  def test_should_check_out_a_slot_folder_left_with_files_and_no_git_file
    left_read_only(slot)
    @worktrees.check_out(slot, @sha)

    assert_equal [".git", "value.txt"], Dir.children(slot).sort
  end

  def test_should_check_out_a_slot_left_with_no_git_file_where_git_still_has_its_entry
    @worktrees.check_out(slot, @sha)
    File.delete(File.join(slot, ".git"))
    left_read_only(slot)
    @worktrees.check_out(slot, @sha)

    assert_equal "#{@sha}\n", @project.git("-C", slot, "rev-parse", "HEAD")
  end

  def test_should_check_out_a_slot_whose_entry_git_dropped
    entry_dropped
    @worktrees.check_out(slot, @sha)

    assert_equal "#{@sha}\n", @project.git("-C", slot, "rev-parse", "HEAD")
  end

  # Lint and build get the slow suite's budget, as in a slot made the first time.
  def test_should_say_it_made_the_slot_s_worktree_again
    entry_dropped

    assert @worktrees.check_out(slot, @sha)
  end

  def test_should_check_out_a_slot_whose_index_a_git_that_died_left_locked
    second = index_left_locked
    @worktrees.check_out(slot, second)

    assert_equal "#{second}\n", @project.git("-C", slot, "rev-parse", "HEAD")
  end

  def test_should_say_it_made_a_slot_whose_index_was_left_locked_again
    second = index_left_locked

    assert @worktrees.check_out(slot, second)
  end

  # git drops the old entry, index.lock and all, rather than adding slot-01.
  def test_should_leave_git_one_entry_for_a_slot_whose_index_was_left_locked
    @worktrees.check_out(slot, index_left_locked)

    assert_equal ["slot-0"], Dir.children(File.join(@project.common_dir, "worktrees"))
  end

  # A commit whose tree is gone is one no worktree checks out, made again or not.
  def test_should_let_out_git_s_refusal_to_make_the_slot_again
    @worktrees.check_out(slot, @sha)
    second = tree_lost(second_commit)
    error = assert_raises(FunCi::Pipeline::Worktrees::GitError) { @worktrees.check_out(slot, second) }

    assert_match(/\Agit worktree add .*unable to read tree/m, error.message)
  end

  private

  def slot = File.join(@worktrees.root, "slot-0")

  # What git's removal leaves of a Go module cache: a read-only folder.
  # Root is denied nothing, so this measures only where tests don't run as
  # root: macOS, and ci.yml's ubuntu-latest job (no container); not
  # script/ci-matrix.sh's Docker.
  def left_read_only(path)
    FileUtils.mkdir_p(File.join(path, "cache", "mod"))
    FileUtils.touch(File.join(path, "cache", "mod", "go.mod"))
    File.chmod(0o555, File.join(path, "cache", "mod"))
  end

  def index_left_locked
    @worktrees.check_out(slot, @sha)
    File.write(File.join(@project.common_dir, "worktrees", "slot-0", "index.lock"), "")
    second_commit
  end

  def second_commit
    @project.write("value.txt", "second\n")
    @project.commit("second")
  end

  def tree_lost(sha)
    tree = @project.git("rev-parse", "#{sha}^{tree}").strip
    File.delete(File.join(@project.common_dir, "objects", tree[0, 2], tree[2..]))
    sha
  end

  def entry_dropped
    @worktrees.check_out(slot, @sha)
    FileUtils.rm_rf(File.join(@project.common_dir, "worktrees", "slot-0"))
  end
end
