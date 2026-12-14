# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/gone_jobs_kit"

# A job that no longer exists goes under its lock: its worktree through git,
# then its job runs with their raw output and its hidden rows, while none of
# its runs is unfinished (acceptance-tests.md, AT-14.12).
class TestGoneJobsRemoval < Minitest::Test
  include GoneJobsKit

  def setup = make_repository_s_folder
  def teardown = remove_repository_s_folder

  def test_should_remove_its_job_runs_and_their_raw_output
    job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    run = job_run("loading-each-file-first")

    remove_the_listed(git_with)

    assert_equal [0, nil], [db.get_first_value("SELECT COUNT(*) FROM job_runs"), raw_outputs.read(run)]
  end

  def test_should_remove_its_worktree_through_git_and_its_lock
    lock = job_lock("prototype", taken_at: THREE_WEEKS_AGO)
    worktree = job_worktree("prototype")
    git = git_with

    remove_the_listed(git)

    assert_equal [[[@repository, worktree]], false], [git.removals, File.exist?(lock)]
  end

  def test_should_remove_its_hidden_rows
    job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    db.execute("INSERT INTO hidden_jobs (project_path, job, kind) VALUES (?, 'loading-each-file-first', 'ignored')",
               [checkout])

    remove_the_listed(git_with)

    assert_equal 0, db.get_first_value("SELECT COUNT(*) FROM hidden_jobs")
  end

  def test_should_keep_its_job_runs_while_one_is_unfinished
    job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    job_run("loading-each-file-first")
    job_run("loading-each-file-first", status: "scheduled")

    remove_the_listed(git_with)

    assert_equal 2, db.get_first_value("SELECT COUNT(*) FROM job_runs")
  end

  def test_should_remove_a_job_where_there_is_no_database
    lock = job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    machine = FunCi::Leftovers::Machine.new(state_dir: state, db: nil, now: NOW)
    kind = FunCi::Leftovers::Kinds::GoneJobs.new(machine, git: git_with)

    kind.remove(kind.leftovers.first)

    refute File.exist?(lock)
  end

  def test_should_keep_a_job_taken_after_the_listing
    lock = job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    kind = kind(git_with)
    listed = kind.leftovers.first
    File.utime(NOW - 3600, NOW - 3600, lock)

    assert_equal [:in_use, true], [kind.remove(listed), File.exist?(lock)]
  end
end
