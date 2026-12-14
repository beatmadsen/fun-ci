# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/project_folder_fixture"
require "fun_ci/leftovers/kinds/bare_folders"
require "fun_ci/leftovers/machine"

# A project folder holding no worktree, whose lock files, queue folders and
# record are all older than a week, is a leftover (acceptance-tests.md,
# AT-14.10).
class TestBareFolders < Minitest::Test
  NOW = Time.new(2026, 12, 14, 12, 0, 0)
  EIGHT_DAYS_AGO = NOW - (8 * 86_400)
  AN_HOUR_AGO = NOW - 3600

  def setup
    @state = Dir.mktmpdir("state")
    @folder = ProjectFolderFixture.new(@state, File.join(@state, "code", "app", ".git"))
    @folder.record(changed: EIGHT_DAYS_AGO)
    @folder.file("jobs/nightly.lock", changed: EIGHT_DAYS_AGO, content: "x" * 20_000)
  end

  def teardown = FileUtils.rm_rf(@state)

  def test_should_list_a_folder_whose_locks_are_unused_for_a_week
    assert_equal [@folder.path], leftovers.map(&:path)
  end

  def test_should_count_the_bytes_of_its_locks
    assert_operator leftovers.first.bytes, :>=, 20_000
  end

  def test_should_not_list_a_folder_whose_lock_was_taken_within_the_week
    @folder.file("worktrees/slot-0.lock", changed: AN_HOUR_AGO)

    assert_empty leftovers
  end

  def test_should_not_list_a_folder_whose_waiting_mark_was_made_within_the_week
    @folder.file("worktrees/waiting/slot-0.lock", changed: AN_HOUR_AGO)

    assert_empty leftovers
  end

  def test_should_not_list_a_folder_whose_branch_turn_was_taken_within_the_week
    @folder.file("slow/0123456789abcdef.lock", changed: AN_HOUR_AGO)

    assert_empty leftovers
  end

  def test_should_not_list_a_folder_unused_for_exactly_a_week
    @folder.file("jobs/nightly.lock", changed: NOW - (7 * 86_400))

    assert_empty leftovers
  end

  def test_should_not_list_a_folder_holding_a_worktree
    @folder.worktree("worktrees/slot-0")

    assert_empty leftovers
  end

  def test_should_count_only_fun_ci_s_entries_in_its_size
    @folder.file("jobs/notes.txt", changed: EIGHT_DAYS_AGO, content: "x" * 100_000)

    assert_operator leftovers.first.bytes, :<, 100_000
  end

  def test_should_say_since_when_the_folder_is_unused
    assert_equal "a project folder with no worktree, unused since 2026-12-06", leftovers.first.reason
  end

  def test_should_say_how_many_entries_of_the_project_s_stay
    @folder.link("worktrees/sibling", @state)
    @folder.link("jobs/thinker", @state)

    assert_equal "a project folder with no worktree, unused since 2026-12-06; 2 entries of the project's stay",
                 leftovers.first.reason
  end

  def test_should_list_an_empty_project_folder_unused_for_a_week
    empty = ProjectFolderFixture.new(@state, File.join(@state, "code", "empty", ".git")).path
    FileUtils.mkdir_p(empty)
    File.utime(EIGHT_DAYS_AGO, EIGHT_DAYS_AGO, empty)

    assert_includes leftovers.map(&:path), empty
  end

  def test_should_remove_a_listed_folder
    kind.remove(leftovers.first)

    refute_path_exists @folder.path
  end

  def test_should_keep_a_folder_used_since_it_was_listed
    listed = leftovers.first
    @folder.file("jobs/nightly.lock", changed: AN_HOUR_AGO)

    assert_equal [:in_use, true], [kind.remove(listed), File.exist?(@folder.path)]
  end

  private

  def kind
    machine = FunCi::Leftovers::Machine.new(state_dir: @state, db: nil, now: NOW)
    FunCi::Leftovers::Kinds::BareFolders.new(machine)
  end

  def leftovers = kind.leftovers
end
