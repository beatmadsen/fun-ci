# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/project_folder_fixture"
require "fun_ci/leftovers/project_entries"
require "fun_ci/leftovers/project_listing"

# What `fun-ci prune --dry-run` prints in a project (acceptance-tests.md,
# AT-14.20): fun-ci's entries for it, each with its size, then the total, with
# nothing written. It runs no git.
class TestProjectListing < Minitest::Test
  NOW = Time.new(2026, 12, 14)
  FOUR_K = ->(_path) { 4096 }

  def setup
    @base = File.realpath(Dir.mktmpdir("listing"))
    @state = File.join(@base, "state")
    @repository = File.join(@base, "code", "app", ".git")
    @project = ProjectFolderFixture.new(@state, @repository)
  end

  def teardown = FileUtils.rm_rf(@base)

  def test_should_list_each_entry_with_its_size_and_place
    @project.worktree("worktrees/slot-0")
    @project.file("worktrees/slot-0.lock", changed: NOW)

    assert_equal ["4.0K  #{place("worktrees/slot-0")}", "4.0K  #{place("worktrees/slot-0.lock")}"], entry_lines
  end

  def test_should_list_a_job_a_turn_and_the_record
    @project.worktree("jobs/soak")
    @project.file("slow/0123456789abcdef.lock", changed: NOW)
    @project.record(changed: NOW)

    assert_equal %w[jobs/soak repository slow/0123456789abcdef.lock], places
  end

  def test_should_total_the_sizes
    @project.worktree("worktrees/slot-0")
    @project.file("worktrees/slot-0.lock", changed: NOW)

    assert_equal "Total: 8.0K", lines.last
  end

  def test_should_list_what_an_older_fun_ci_kept_with_its_place_in_full
    slot = File.join(@repository, "fun-ci", "worktrees", "slot-0")
    FileUtils.mkdir_p(slot)
    File.write(File.join(slot, ".git"), "gitdir: #{@repository}/worktrees/slot-0\n")

    assert_equal ["4.0K  #{slot}"], entry_lines
  end

  def test_should_list_the_lock_beside_what_an_older_fun_ci_kept
    lock = File.join(@repository, "fun-ci", "jobs", "soak.lock")
    FileUtils.mkdir_p(File.dirname(lock))
    File.write(lock, "")

    assert_equal ["4.0K  #{lock}"], entry_lines
  end

  def test_should_not_list_a_file_of_the_older_folder_that_is_no_lock_of_fun_ci_s
    notes = File.join(@repository, "fun-ci", "worktrees", "notes.lock")
    FileUtils.mkdir_p(File.dirname(notes))
    File.write(notes, "")

    assert_equal [FunCi::Leftovers::ProjectListing::NOTHING], lines
  end

  # A bare repository holding its worktrees, one of which is named fun-ci.
  def test_should_not_list_a_checkout_at_the_older_folder_s_place
    lock = File.join(@repository, "fun-ci", "jobs", "Gemfile.lock")
    FileUtils.mkdir_p(File.dirname(lock))
    File.write(lock, "")
    File.write(File.join(@repository, "fun-ci", ".git"), "gitdir: #{@repository}/worktrees/fun-ci\n")

    assert_equal [FunCi::Leftovers::ProjectListing::NOTHING], lines
  end

  def test_should_not_list_what_is_the_project_s
    @project.worktree("worktrees/slot-0")
    @project.file("worktrees/notes.txt", changed: NOW)

    assert_equal ["worktrees/slot-0"], places
  end

  def test_should_say_there_is_nothing_when_fun_ci_kept_nothing
    assert_equal ["Nothing of fun-ci's to remove."], lines
  end

  def test_should_write_nothing
    @project.worktree("worktrees/slot-0")
    before = Dir.glob(File.join(@state, "**", "*"), File::FNM_DOTMATCH).sort
    lines

    assert_equal before, Dir.glob(File.join(@state, "**", "*"), File::FNM_DOTMATCH).sort
  end

  private

  def place(relative) = "projects/#{File.basename(@project.path)}/#{relative}"

  def lines
    entries = FunCi::Leftovers::ProjectEntries.new(@project.path, @repository)
    FunCi::Leftovers::ProjectListing.new(@state, entries, size: FOUR_K).lines
  end

  def entry_lines = lines[0...-1].sort

  # What each entry line names, in the project's folder.
  def places = entry_lines.map { |line| line.split("  ", 2).last.delete_prefix(place("")) }
end
