# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/leftovers/trace"
require "digest"

# Which repository a project folder under the state directory is for
# (architecture.md, State and its lifetimes): its record says, or, in a folder
# fun-ci 2.5.0 made before records, a worktree's .git file, which names
# <common dir>/worktrees/<id>. A folder holding only locks can't say.
class TestLeftoversTrace < Minitest::Test
  REPOSITORY = "/Users/someone/code/app/.git"

  def setup
    @state = Dir.mktmpdir("state")
  end

  def teardown = FileUtils.rm_rf(@state)

  def test_should_trace_a_folder_through_its_record
    folder = folder_for(REPOSITORY)
    write(folder, "repository", "#{REPOSITORY}\n")

    assert_equal REPOSITORY, FunCi::Leftovers::Trace.repository(folder)
  end

  def test_should_trace_a_folder_without_a_record_through_a_slot_s_worktree
    folder = folder_for(REPOSITORY)
    write(folder, "worktrees/slot-0/.git", "gitdir: #{REPOSITORY}/worktrees/slot-0\n")

    assert_equal REPOSITORY, FunCi::Leftovers::Trace.repository(folder)
  end

  def test_should_trace_a_folder_without_a_record_through_a_job_s_worktree
    folder = folder_for(REPOSITORY)
    write(folder, "jobs/nightly/.git", "gitdir: #{REPOSITORY}/worktrees/nightly\n")

    assert_equal REPOSITORY, FunCi::Leftovers::Trace.repository(folder)
  end

  # git may name the repository through a link, as /var names /private/var on
  # macOS; the folder is named for the real path.
  def test_should_trace_a_worktree_that_names_its_repository_through_a_link
    real = File.join(File.realpath(@state), "real", "app", ".git")
    FileUtils.mkdir_p(real)
    File.symlink(File.join(@state, "real"), File.join(@state, "linked"))
    folder = folder_for(real)
    write(folder, "worktrees/slot-0/.git", "gitdir: #{@state}/linked/app/.git/worktrees/slot-0\n")

    assert_equal real, FunCi::Leftovers::Trace.repository(folder)
  end

  # git writes a relative path where worktree.useRelativePaths is set.
  def test_should_trace_a_worktree_that_names_its_repository_relative_to_itself
    folder = folder_for(File.join(File.realpath(@state), "app", ".git"))
    write(folder, "worktrees/slot-0/.git", "gitdir: ../../../../app/.git/worktrees/slot-0\n")

    assert_equal File.join(File.realpath(@state), "app", ".git"), FunCi::Leftovers::Trace.repository(folder)
  end

  def test_should_trace_nothing_through_a_worktree_of_a_repository_the_folder_is_not_named_for
    folder = folder_for(REPOSITORY)
    write(folder, "worktrees/slot-0/.git", "gitdir: /Users/someone/code/other/.git/worktrees/slot-0\n")

    assert_nil FunCi::Leftovers::Trace.repository(folder)
  end

  # A clone, say, that someone made where a slot's worktree would be.
  def test_should_trace_nothing_through_a_slot_whose_git_is_a_folder
    folder = folder_for(REPOSITORY)
    FileUtils.mkdir_p(File.join(folder, "worktrees/slot-0/.git"))

    assert_nil FunCi::Leftovers::Trace.repository(folder)
  end

  def test_should_trace_nothing_from_a_folder_holding_only_locks
    folder = folder_for(REPOSITORY)
    write(folder, "worktrees/slot-0.lock", "")
    write(folder, "jobs/nightly.lock", "")

    assert_nil FunCi::Leftovers::Trace.repository(folder)
  end

  private

  def folder_for(repository)
    name = "#{File.basename(File.dirname(repository))}-#{Digest::SHA256.hexdigest(repository)[0, 12]}"
    File.join(File.realpath(@state), "projects", name)
  end

  def write(folder, path, content)
    FileUtils.mkdir_p(File.dirname(File.join(folder, path)))
    File.write(File.join(folder, path), content)
  end
end
