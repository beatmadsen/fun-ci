# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/gone_jobs_kit"

# The dry run reads the database as the fun-ci that last ran left it, never
# migrated (acceptance-tests.md, AT-14.4): in one of fun-ci 2.5, whose job runs
# name no repository, a gone job's runs are those of the repository's
# checkouts (AT-14.12).
class TestGoneJobsOldDatabase < Minitest::Test
  include GoneJobsKit

  ONE_WEEK_AGO = NOW - (7 * 86_400)

  def setup
    make_repository_s_folder
    db.execute("ALTER TABLE job_runs DROP COLUMN repository")
  end

  def teardown = remove_repository_s_folder

  def test_should_list_a_job_whose_checkout_ran_it_two_weeks_ago_or_before
    job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    checkout_run("loading-each-file-first", at: THREE_WEEKS_AGO)

    assert_match(/, 1 job run\z/, leftovers(git_with).first.reason)
  end

  def test_should_not_list_a_job_whose_checkout_ran_it_within_two_weeks
    job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    checkout_run("loading-each-file-first", at: ONE_WEEK_AGO)

    assert_empty leftovers(git_with)
  end
end
