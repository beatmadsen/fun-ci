# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/pipeline/worktree_link"

# A worktree's .git file is working while it names an entry git still has.
class TestWorktreeLink < Minitest::Test
  def setup
    @root = Dir.mktmpdir("link")
    @worktree = File.join(@root, "slot-0")
    @entry = File.join(@root, "entry")
    FileUtils.mkdir_p([@worktree, @entry])
  end

  def teardown = FileUtils.rm_rf(@root)

  def test_should_work_when_the_git_file_names_a_folder_by_its_absolute_path
    assert_working "gitdir: #{@entry}\n"
  end

  def test_should_work_when_the_git_file_names_a_folder_relative_to_the_worktree
    assert_working "gitdir: ../entry\n"
  end

  def test_should_not_work_when_the_folder_the_git_file_names_is_gone
    refute_working "gitdir: #{File.join(@root, "dropped")}\n"
  end

  def test_should_not_work_when_the_git_file_names_a_file
    FileUtils.touch(File.join(@root, "notes"))

    refute_working "gitdir: ../notes\n"
  end

  def test_should_not_work_when_the_git_file_names_nothing
    refute_working "nonsense\n"
  end

  def test_should_not_work_without_a_git_file
    refute_predicate link, :working?
  end

  def test_should_not_work_when_git_is_a_folder
    FileUtils.mkdir_p(File.join(@worktree, ".git"))

    refute_predicate link, :working?
  end

  def test_should_not_work_when_the_worktree_is_a_file
    FileUtils.rm_rf(@worktree)
    FileUtils.touch(@worktree)

    refute_predicate link, :working?
  end

  private

  def link = FunCi::Pipeline::WorktreeLink.new(@worktree)

  def assert_working(git_file)
    File.write(File.join(@worktree, ".git"), git_file)
    assert_predicate link, :working?
  end

  def refute_working(git_file)
    File.write(File.join(@worktree, ".git"), git_file)
    refute_predicate link, :working?
  end
end
