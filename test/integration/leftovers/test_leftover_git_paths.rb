# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/leftovers/git"

# The paths Leftovers::Git removes: a folder of fun-ci's that git has no entry
# for goes as a folder, and a path that leads out of fun-ci's folders, through
# a link, stays.
class TestLeftoverGitPaths < Minitest::Test
  REPOSITORY = "/code/app/.git"
  SLOT = "projects/app-0123456789ab/worktrees/slot-1"

  def setup
    @state = Dir.mktmpdir("state")
    @worktrees = File.join(@state, "projects", "app-0123456789ab", "worktrees")
    FileUtils.mkdir_p(@worktrees)
    @calls = []
  end

  def teardown = FileUtils.rm_rf(@state)

  def test_should_delete_a_folder_git_has_no_entry_for
    slot = File.join(@worktrees, "slot-1")
    FileUtils.mkdir_p(File.join(slot, "vendor"))
    git = FunCi::Leftovers::Git.new(@state, runner: ->(_argv) { ["worktree /code/app\n", true] })

    git.remove_worktree(REPOSITORY, slot)

    refute File.exist?(slot)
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
