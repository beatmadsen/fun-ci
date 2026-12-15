# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/leftovers/git"
require "fun_ci/leftovers/own_entries"
require "fun_ci/pipeline/worktrees"

# A removal cut short (the daily cleanup's group killed at five minutes, a
# crash, Ctrl-C) leaves a slot fun-ci still knows as its own, so the next
# cleanup finishes it: the worktree's contents go before git runs, and its
# .git, which names the repository, goes last.
class TestLeftoverGitCutShort < Minitest::Test
  class Killed < StandardError; end

  REPOSITORY = "/code/app/.git"
  KILLED = ->(_argv) { raise Killed, "killed as git started" }
  NO_ENTRY = ->(_argv) { ["worktree /code/app\n", true] }

  def setup
    @state = Dir.mktmpdir("state")
    folder = File.join(@state, "projects", FunCi::Pipeline::Worktrees.folder_name(REPOSITORY))
    @slot = FileUtils.mkdir_p(File.join(folder, "worktrees", "slot-3")).first
    File.write(File.join(@slot, ".git"), "gitdir: #{REPOSITORY}/worktrees/slot-3\n")
    FileUtils.mkdir_p(File.join(@slot, "vendor", "cache"))
    File.write(File.join(@slot, "README"), "hello\n")
  end

  def teardown = FileUtils.rm_rf(@state)

  def test_should_leave_only_the_git_file_when_cut_short_as_git_starts
    cut_short

    assert_equal [".git"], Dir.children(@slot)
  end

  def test_should_still_know_a_slot_cut_short_as_fun_ci_s
    cut_short

    assert_equal [File.realpath(@slot)], FunCi::Leftovers::OwnEntries.new(File.realpath(@state)).worktrees
  end

  def test_should_finish_a_removal_cut_short_the_next_time
    cut_short
    FunCi::Leftovers::Git.new(@state, runner: NO_ENTRY).remove_worktree(REPOSITORY, @slot)

    refute File.exist?(@slot)
  end

  private

  def cut_short
    assert_raises(Killed) { FunCi::Leftovers::Git.new(@state, runner: KILLED).remove_worktree(REPOSITORY, @slot) }
  end
end
