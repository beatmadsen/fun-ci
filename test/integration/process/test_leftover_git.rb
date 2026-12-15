# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/imported_repo"
require "fun_ci/leftovers/git"

# Leftovers::Git against real git (acceptance-tests.md, AT-14.11): what git
# lists as a repository's worktrees, what `git worktree remove` takes, and
# the job scripts its branches' heads have.
# The commands and their parsing are pinned in test_leftover_git.rb.
class TestLeftoverGit < Minitest::Test
  MADE_AT = 1_700_000_000
  OLD_BRANCH_S_JOB = { ".fun-ci/daily/browser.sh" => "true\n" }.freeze

  def setup
    @repo = ImportedRepo.create.commit("refs/heads/main", { "a.txt" => "a\n" }, at: MADE_AT)
    @repo.commit("refs/heads/old", OLD_BRANCH_S_JOB, at: MADE_AT, from: "refs/heads/main").import(moved_at: MADE_AT)
    @state = Dir.mktmpdir("state")
    @review = File.join(@state, "review")
    @slot = File.join(@state, "projects", "app-0123456789ab", "worktrees", "slot-1")
    @repo.git("worktree", "add", "--detach", @review, "main")
    @repo.git("worktree", "add", "--detach", @slot, "main")
  end

  def teardown
    FileUtils.chmod_R("u+w", @state)
    FileUtils.rm_rf(@state)
    @repo.remove
  end

  def test_should_list_the_checkout_and_a_worktree_added_by_hand_but_not_a_slot
    assert_equal [File.realpath(@repo.dir), File.realpath(@review)], git.checkouts(repository)
  end

  def test_should_remove_a_slot_with_git_s_entry_for_it_and_keep_the_hand_added_worktree_s
    git.remove_worktree(repository, @slot)

    listed = @repo.git("worktree", "list", "--porcelain").scan(/^worktree (.+)$/).flatten
    assert_equal [false, [File.realpath(@repo.dir), File.realpath(@review)]], [File.exist?(@slot), listed]
  end

  # git alone fails on a read-only folder (a Go module cache), yet drops its entry.
  # Root is denied nothing, so this measures only where tests don't run as
  # root: macOS, and ci.yml's ubuntu-latest job (no container); not
  # script/ci-matrix.sh's Docker.
  def test_should_remove_a_slot_holding_a_read_only_folder_with_git_s_entry_for_it
    FileUtils.mkdir_p(File.join(@slot, "cache", "mod"))
    File.chmod(0o555, File.join(@slot, "cache"))
    git.remove_worktree(repository, @slot)

    listed = @repo.git("worktree", "list", "--porcelain").scan(/^worktree (.+)$/).flatten
    assert_equal [false, [File.realpath(@repo.dir), File.realpath(@review)]], [File.exist?(@slot), listed]
  end

  def test_should_name_a_job_whose_script_only_a_branch_s_head_has
    assert_equal ["browser"], git.branch_jobs(repository)
  end

  # A removal the daily cleanup's watchdog cut short leaves git's entry for a
  # slot whose folder is gone (acceptance-tests.md, AT-14.19).
  def test_should_drop_git_s_entry_for_a_slot_whose_folder_is_gone
    FileUtils.rm_rf(@slot)
    git.remove_worktree(repository, @slot)

    listed = @repo.git("worktree", "list", "--porcelain").scan(/^worktree (.+)$/).flatten
    assert_equal [File.realpath(@repo.dir), File.realpath(@review)], listed
  end

  private

  def git = FunCi::Leftovers::Git.new(@state)
  def repository = File.realpath(File.join(@repo.dir, ".git"))
end
