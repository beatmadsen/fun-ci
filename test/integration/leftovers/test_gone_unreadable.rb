# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/checkout_rows_kit"
require_relative "../../support/project_folder_fixture"
require_relative "../../support/refusing_disk"
require "fun_ci/leftovers/kinds/gone_checkouts"
require "fun_ci/leftovers/kinds/gone_repositories"
require "fun_ci/leftovers/kinds/old_runs"
require "fun_ci/leftovers/machine"

# A checkout or a repository fun-ci can't read, or that sits under an empty
# folder (a mount point whose disk is away), is not gone, so neither its rows
# nor its project folder go, and its old runs go as any checkout's
# (acceptance-tests.md, AT-14.13, AT-14.15, AT-14.18).
class TestGoneUnreadable < Minitest::Test
  include CheckoutRowsKit

  EIGHT_DAYS_AGO = NOW - (8 * 86_400)

  def setup = open_database
  def teardown = close_database

  def test_should_not_list_a_checkout_under_an_empty_folder
    add_run(File.join(empty_folder, "checkout"))

    assert_empty checkouts.leftovers
  end

  def test_should_not_list_a_checkout_it_can_t_stat
    add_run(File.join(@dir, "shut", "checkout"))

    assert_empty checkouts(RefusingDisk.new(File.join(@dir, "shut"))).leftovers
  end

  def test_should_keep_the_rows_of_a_listed_checkout_it_can_no_longer_stat
    add_run(GONE)
    listed = checkouts.leftovers.first

    assert_equal [:in_use, 1], [checkouts(RefusingDisk.new(GONE)).remove(listed), row_count("pipeline_runs", GONE)]
  end

  def test_should_not_list_the_folder_of_a_repository_under_an_empty_folder
    project_folder(File.join(empty_folder, "app", ".git"))

    assert_empty repositories.leftovers
  end

  def test_should_not_list_the_folder_of_a_repository_it_can_t_stat
    project_folder(File.join(@dir, "shut", "app", ".git"))

    assert_empty repositories(RefusingDisk.new(File.join(@dir, "shut"))).leftovers
  end

  def test_should_keep_a_listed_folder_whose_repository_it_can_no_longer_stat
    folder = project_folder(File.join(@dir, "code", "app", ".git"))
    listed = repositories.leftovers.first

    assert_equal [:in_use, true], [repositories(RefusingDisk.new(File.join(@dir, "code"))).remove(listed),
                                   File.exist?(folder.path)]
  end

  def test_should_list_the_old_runs_of_a_checkout_under_an_empty_folder
    two_commits(File.join(empty_folder, "checkout"))

    assert_equal ["#{empty_folder}/checkout: old runs"], old_runs.leftovers.map(&:path)
  end

  def test_should_list_the_old_runs_of_a_checkout_it_can_t_stat
    two_commits(GONE)

    assert_equal ["#{GONE}: old runs"], old_runs(RefusingDisk.new(GONE)).leftovers.map(&:path)
  end

  private

  def two_commits(path)
    add_run(path, commit: "c0")
    add_run(path, commit: "c1")
  end

  def old_runs(disk = FunCi::Leftovers::LocalDisk)
    FunCi::Leftovers::Kinds::OldRuns.new(machine, keep: 1, disk: disk)
  end

  def empty_folder = File.join(@dir, "mnt").tap { |dir| FileUtils.mkdir_p(dir) }
  def machine = FunCi::Leftovers::Machine.new(state_dir: @dir, db: @db, now: NOW)

  def checkouts(disk = FunCi::Leftovers::LocalDisk)
    FunCi::Leftovers::Kinds::GoneCheckouts.new(machine, disk: disk)
  end

  def repositories(disk = FunCi::Leftovers::LocalDisk)
    FunCi::Leftovers::Kinds::GoneRepositories.new(machine, disk: disk)
  end

  # A project folder traced to the repository, unused for eight days.
  def project_folder(repository)
    folder = ProjectFolderFixture.new(@dir, repository)
    folder.record(changed: EIGHT_DAYS_AGO)
    folder.file("worktrees/slot-0.lock", changed: EIGHT_DAYS_AGO)
    folder
  end
end
