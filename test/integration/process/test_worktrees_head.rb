# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/imported_repo"
require "fun_ci/pipeline/worktrees"

# A job runs its branch's newest commit (AT-13.35): Worktrees#head reads it
# from the project's repository, and answers nil, never raises, for a branch
# the repository no longer has.
class TestWorktreesHead < Minitest::Test
  MADE_AT = 1_700_000_000

  def setup
    @project = ImportedRepo.create
    @project.commit("refs/heads/main", { "value.txt" => "first\n" }, at: MADE_AT)
            .commit("refs/heads/main", { "value.txt" => "second\n" }, at: MADE_AT + 1)
            .import(moved_at: MADE_AT + 1)
    @worktrees = FunCi::Pipeline::Worktrees.new(@project.dir)
  end

  def teardown = @project.remove

  def test_should_name_the_newest_commit_of_a_branch
    newest = @project.git("rev-parse", "refs/heads/main").strip

    assert_equal newest, @worktrees.head("main")
  end

  def test_should_name_no_head_for_a_branch_that_is_gone
    assert_nil @worktrees.head("deleted-branch")
  end
end
