# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/gone_jobs_kit"

# A gone job's two weeks, and the job runs that go with it, count the runs of
# its repository, whichever checkout recorded them, one that is gone too
# (acceptance-tests.md, AT-14.12 and AT-14.22).
class TestGoneJobsRuns < Minitest::Test
  include GoneJobsKit

  ONE_WEEK_AGO = NOW - (7 * 86_400)
  FIVE_WEEKS_AGO = NOW - (35 * 86_400)

  def setup = make_repository_s_folder
  def teardown = remove_repository_s_folder

  def test_should_not_list_a_job_the_repository_ran_within_two_weeks
    job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    repository_run("loading-each-file-first", project: gone_checkout, at: ONE_WEEK_AGO)

    assert_empty leftovers(git_with)
  end

  def test_should_say_it_was_untaken_since_the_repository_s_latest_run
    job_lock("loading-each-file-first", taken_at: FIVE_WEEKS_AGO)
    repository_run("loading-each-file-first", project: gone_checkout, at: THREE_WEEKS_AGO)

    assert_match(/untaken since 2026-11-23,/, leftovers(git_with).first.reason)
  end

  def test_should_count_a_run_a_gone_checkout_recorded
    job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    repository_run("loading-each-file-first", project: gone_checkout, at: THREE_WEEKS_AGO)
    keep_the_gone_checkout_in_use

    assert_match(/, 1 job run\z/, leftovers(git_with).first.reason)
  end

  def test_should_not_count_a_run_of_another_repository
    job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    repository_run("loading-each-file-first", project: gone_checkout, at: THREE_WEEKS_AGO, repository: "/other/.git")

    assert_match(/, 0 job runs\z/, leftovers(git_with).first.reason)
  end

  def test_should_count_its_runs_raw_output_in_its_size
    lock = job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    raw_file = File.join(state, "raw-jobs", "#{job_run("loading-each-file-first")}.gz")

    assert_equal [lock, raw_file].sum { |path| File.lstat(path).blocks * 512 }, leftovers(git_with).first.bytes
  end

  def test_should_remove_a_run_a_gone_checkout_recorded
    job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    repository_run("loading-each-file-first", project: gone_checkout, at: THREE_WEEKS_AGO)
    keep_the_gone_checkout_in_use

    remove_the_listed(git_with)

    assert_equal 0, db.get_first_value("SELECT COUNT(*) FROM job_runs")
  end

  # Kinds::GoneCheckouts takes a checkout gone and unused for a week, its job runs with it.
  def test_should_not_count_a_run_of_a_checkout_the_gone_checkouts_take
    job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    repository_run("loading-each-file-first", project: gone_checkout, at: THREE_WEEKS_AGO)

    assert_match(/, 0 job runs\z/, leftovers(git_with).first.reason)
  end

  def test_should_leave_a_run_of_a_checkout_the_gone_checkouts_take
    job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    repository_run("loading-each-file-first", project: gone_checkout, at: THREE_WEEKS_AGO)

    remove_the_listed(git_with)

    assert_equal 1, db.get_first_value("SELECT COUNT(*) FROM job_runs")
  end

  def test_should_not_count_the_raw_output_of_a_run_the_gone_checkouts_take_in_its_size
    lock = job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    repository_run("loading-each-file-first", project: gone_checkout, at: THREE_WEEKS_AGO)
    raw_outputs.write(db.last_insert_row_id, "output of a run in a checkout that is gone\n")

    assert_equal File.lstat(lock).blocks * 512, leftovers(git_with).first.bytes
  end

  # Kinds::GoneCheckouts leaves a checkout with an unfinished run, so its job runs go with the job.
  def test_should_remove_a_run_of_a_gone_checkout_with_an_unfinished_run
    job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    repository_run("loading-each-file-first", project: gone_checkout, at: THREE_WEEKS_AGO)
    db.execute("INSERT INTO pipeline_runs (project_path, status, created_at) VALUES (?, 'running', ?)",
               [gone_checkout, THREE_WEEKS_AGO.utc.iso8601])

    remove_the_listed(git_with)

    assert_equal 0, db.get_first_value("SELECT COUNT(*) FROM job_runs")
  end

  # A worktree of the user's moved away, which git still lists among the checkouts.
  def test_should_leave_a_hidden_row_of_a_checkout_the_gone_checkouts_take
    job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    repository_run("loading-each-file-first", project: gone_checkout, at: THREE_WEEKS_AGO)
    db.execute("INSERT INTO hidden_jobs (project_path, job, kind, hidden_at) VALUES (?, ?, 'ignored', ?)",
               [gone_checkout, "loading-each-file-first", THREE_WEEKS_AGO.utc.iso8601])

    remove_the_listed(FakeLeftoverGit.new(checkouts: { @repository => [checkout, gone_checkout] }))

    assert_equal 1, db.get_first_value("SELECT COUNT(*) FROM hidden_jobs")
  end

  def test_should_keep_a_job_the_repository_ran_after_the_listing
    lock = job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    kind = kind(git_with)
    listed = kind.leftovers.first
    repository_run("loading-each-file-first", project: gone_checkout, at: NOW - 3600)

    assert_equal [:in_use, true], [kind.remove(listed), File.exist?(lock)]
  end

  private

  # A run of the gone checkout three days ago, so Kinds::GoneCheckouts leaves its rows.
  def keep_the_gone_checkout_in_use
    stamp = (NOW - (3 * 86_400)).utc.iso8601
    db.execute("INSERT INTO pipeline_runs (project_path, status, created_at, updated_at) VALUES (?, 'completed', ?, ?)",
               [gone_checkout, stamp, stamp])
  end
end
