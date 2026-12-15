# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/leftovers/git"

# The paths Leftovers::Git removes: a folder of fun-ci's that git has no entry
# for goes as a folder, read-only folders in it too, a path that leads out of
# fun-ci's folders, through a link, stays, and a removal that leaves the folder
# is an error.
class TestLeftoverGitPaths < Minitest::Test
  REPOSITORY = "/code/app/.git"
  SLOT = "projects/app-0123456789ab/worktrees/slot-1"

  def setup
    @state = Dir.mktmpdir("state")
    @worktrees = File.join(@state, "projects", "app-0123456789ab", "worktrees")
    FileUtils.mkdir_p(@worktrees)
    @calls = []
  end

  def teardown
    FileUtils.chmod_R("u+w", @state)
    FileUtils.rm_rf(@state)
  end

  def test_should_delete_a_folder_git_has_no_entry_for
    slot = File.join(@worktrees, "slot-1")
    FileUtils.mkdir_p(File.join(slot, "vendor"))
    git = FunCi::Leftovers::Git.new(@state, runner: ->(_argv) { ["worktree /code/app\n", true] })

    git.remove_worktree(REPOSITORY, slot)

    refute File.exist?(slot)
  end

  # A Go module cache is read-only; git's own removal leaves it, and its entry gone.
  # Root is denied nothing, so this measures only where tests don't run as
  # root: macOS, and ci.yml's ubuntu-latest job (no container); not
  # script/ci-matrix.sh's Docker.
  def test_should_delete_a_folder_git_has_no_entry_for_holding_a_read_only_folder
    slot = File.join(@worktrees, "slot-1")
    FileUtils.mkdir_p(File.join(slot, "cache", "mod"))
    FileUtils.touch(File.join(slot, "cache", "mod", "go.mod"))
    File.chmod(0o555, File.join(slot, "cache", "mod"))
    git = FunCi::Leftovers::Git.new(@state, runner: ->(_argv) { ["worktree /code/app\n", true] })

    git.remove_worktree(REPOSITORY, slot)

    refute File.exist?(slot)
  end

  def test_should_leave_the_mode_of_a_folder_a_link_in_the_worktree_leads_to
    outside = FileUtils.mkdir_p(File.join(@state, "elsewhere")).first.tap { |folder| File.chmod(0o555, folder) }
    slot = FileUtils.mkdir_p(File.join(@worktrees, "slot-1")).first
    File.symlink(outside, File.join(slot, "link"))
    git = FunCi::Leftovers::Git.new(@state, runner: ->(_argv) { ["worktree /code/app\n", true] })

    git.remove_worktree(REPOSITORY, slot)

    assert_equal 0o555, File.stat(outside).mode & 0o777
  end

  def test_should_raise_when_the_worktree_is_still_there_after_git_said_it_removed_it
    slot = FileUtils.mkdir_p(File.join(File.realpath(@worktrees), "slot-1")).first
    git = FunCi::Leftovers::Git.new(@state, runner: recorder("worktree #{slot}\n"))

    assert_raises(FunCi::Leftovers::Git::Error) { git.remove_worktree(REPOSITORY, slot) }
  end

  # The state folder named through a link, as /var names /private/var on
  # macOS; git records the real path.
  def test_should_remove_git_s_entry_for_a_slot_whose_folder_is_gone
    linked = File.join(@state, "linked").tap { |link| File.symlink(@state, link) }
    slot = File.join(File.realpath(@worktrees), "slot-1")
    git = FunCi::Leftovers::Git.new(linked, runner: recorder("worktree #{slot}\n"))

    git.remove_worktree(REPOSITORY, File.join(linked, SLOT))

    assert_equal %W[worktree remove --force #{slot}], @calls.last.drop(4)
  end

  def test_should_refuse_a_link_that_leads_outside_fun_ci_s_folders
    File.symlink(FileUtils.mkdir_p(File.join(@state, "checkout")).first, File.join(@worktrees, "slot-1"))
    git = FunCi::Leftovers::Git.new(@state, runner: ->(argv) { flunk "ran #{argv.join(" ")}" })

    assert_raises(FunCi::Leftovers::Git::Error) { git.remove_worktree(REPOSITORY, File.join(@worktrees, "slot-1")) }
  end

  private

  # A runner that keeps each argv and answers with git's listing.
  def recorder(listing)
    lambda do |argv|
      @calls << argv
      [listing, true]
    end
  end
end
