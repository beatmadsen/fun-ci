# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/job_checkout"
require "fun_ci/persistence/database"
require "fun_ci/persistence/job_runs"
require "fun_ci/jobs/due_jobs"

# A daily or weekly job runs once a period per repository, whichever of its
# checkouts starts it (acceptance-tests.md, AT-14.22): each short-lived
# checkout, such as an agent's worktree, used to find every job never run.
class TestJobDuePerRepository < Minitest::Test
  include DatabaseTestSetup

  NOW = Time.utc(2026, 10, 1, 12)
  REPOSITORY = "/repositories/shop/.git"

  def setup
    setup_test_db
    @first = checkout("first")
    @second = checkout("second")
  end

  def teardown = teardown_test_db

  def test_should_not_start_a_job_that_ran_within_its_period_in_another_checkout_of_the_repository
    FunCi::Persistence::JobRuns.new(@db, @first).claim(nightly(@first), commit: { sha: "a", branch: "main" },
                                                                        lock_file: "/l", now: NOW - 3600)

    assert_empty FunCi::Jobs::DueJobs.new(@second, @db, FunCi::Jobs::Folders.new(@second.project).jobs, now: NOW).list
  end

  def test_should_count_a_run_kept_before_runs_named_their_repository_in_the_checkout_that_ran_it
    @db.execute("INSERT INTO job_runs (project_path, job, cadence, status, started_at) " \
                "VALUES (?, 'nightly', 'daily', 'completed', ?)", [@first.project, (NOW - 3600).iso8601(3)])

    assert_empty FunCi::Jobs::DueJobs.new(@first, @db, FunCi::Jobs::Folders.new(@first.project).jobs, now: NOW).list
  end

  private

  def nightly(checkout) = FunCi::Jobs::Folders.new(checkout.project).jobs.first

  def checkout(name)
    project = File.join(@dir, name)
    script = File.join(project, ".fun-ci", "daily", "nightly.sh")
    FileUtils.mkdir_p(File.dirname(script))
    File.write(script, "#!/bin/sh\n")
    File.chmod(0o755, script)
    JobCheckout.of(project, repository: REPOSITORY)
  end
end
