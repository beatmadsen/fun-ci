# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/git_project"
require "fun_ci/pipeline/worktrees"

# A slot's worktree left half removed (git's removal stopped by a read-only
# folder, or killed) is no worktree git can check out in: its .git file is
# gone, or names an entry git dropped. The next run handed the slot makes it
# again, as cold as a slot made the first time.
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

  def entry_dropped
    @worktrees.check_out(slot, @sha)
    FileUtils.rm_rf(File.join(@project.common_dir, "worktrees", "slot-0"))
  end
end
