# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/project_folder_fixture"
require "fun_ci/leftovers/kinds/gone_repositories"
require "fun_ci/leftovers/machine"

# The folder of a repository that is gone is a leftover once nothing in it
# was used for a week (acceptance-tests.md, AT-14.13).
class TestGoneRepositories < Minitest::Test
  NOW = Time.new(2026, 12, 14, 12, 0, 0)
  EIGHT_DAYS_AGO = NOW - (8 * 86_400)
  AN_HOUR_AGO = NOW - 3600
  MISSING = ->(_path) { false }

  def setup
    @state = Dir.mktmpdir("state")
    @repository = File.join(@state, "code", "app", ".git")
    @folder = folder_for(@repository)
  end

  def teardown = FileUtils.rm_rf(@state)

  def test_should_list_the_folder_of_a_gone_repository_unused_for_a_week
    assert_equal [@folder.path], leftovers.map(&:path)
  end

  def test_should_count_its_worktrees_in_its_size
    File.write(File.join(@folder.within("worktrees/slot-0"), "build.log"), "x" * 20_000)

    assert_operator leftovers.first.bytes, :>=, 20_000
  end

  def test_should_say_which_repository_is_gone
    assert_equal "the folder of #{@repository}, which is gone, unused since 2026-12-06", leftovers.first.reason
  end

  def test_should_not_list_the_folder_of_a_repository_that_exists
    FileUtils.mkdir_p(@repository)

    assert_empty leftovers
  end

  def test_should_not_list_a_repository_under_a_mount_root_while_it_is_missing
    @folder = folder_for("/Volumes/disk/app/.git")
    FileUtils.rm_rf(folder_for(@repository).path)

    assert_empty leftovers(exist: MISSING)
  end

  def test_should_not_list_a_folder_used_within_the_week
    @folder.file("worktrees/slot-0.lock", changed: AN_HOUR_AGO)

    assert_empty leftovers
  end

  def test_should_not_list_a_folder_traced_to_no_repository
    FileUtils.rm_rf([@folder.within("repository"), @folder.within("worktrees/slot-0")])

    assert_empty leftovers
  end

  def test_should_remove_a_listed_folder
    kind.remove(leftovers.first)

    refute_path_exists @folder.path
  end

  def test_should_keep_a_folder_used_since_it_was_listed
    listed = leftovers.first
    @folder.file("worktrees/slot-0.lock", changed: AN_HOUR_AGO)

    assert_equal [:in_use, true], [kind.remove(listed), File.exist?(@folder.path)]
  end

  private

  # A folder traced to its repository through its record, holding a slot.
  def folder_for(repository)
    folder = ProjectFolderFixture.new(@state, repository)
    folder.record(changed: EIGHT_DAYS_AGO)
    folder.worktree("worktrees/slot-0")
    folder.file("worktrees/slot-0.lock", changed: EIGHT_DAYS_AGO)
    folder
  end

  def kind(exist: File.method(:exist?))
    machine = FunCi::Leftovers::Machine.new(state_dir: @state, db: nil, now: NOW)
    FunCi::Leftovers::Kinds::GoneRepositories.new(machine, exist: exist)
  end

  def leftovers(exist: File.method(:exist?)) = kind(exist: exist).leftovers
end
