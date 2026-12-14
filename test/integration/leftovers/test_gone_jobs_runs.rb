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

    assert_match(/, 1 job run\z/, leftovers(git_with).first.reason)
  end

  def test_should_not_count_a_run_of_another_repository
    job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    repository_run("loading-each-file-first", project: gone_checkout, at: THREE_WEEKS_AGO, repository: "/other/.git")

    assert_match(/, 0 job runs\z/, leftovers(git_with).first.reason)
  end

  def test_should_remove_a_run_a_gone_checkout_recorded
    job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    repository_run("loading-each-file-first", project: gone_checkout, at: THREE_WEEKS_AGO)

    remove_the_listed(git_with)

    assert_equal 0, db.get_first_value("SELECT COUNT(*) FROM job_runs")
  end

  def test_should_keep_a_job_the_repository_ran_after_the_listing
    lock = job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    kind = kind(git_with)
    listed = kind.leftovers.first
    repository_run("loading-each-file-first", project: gone_checkout, at: NOW - 3600)

    assert_equal [:in_use, true], [kind.remove(listed), File.exist?(lock)]
  end
end
