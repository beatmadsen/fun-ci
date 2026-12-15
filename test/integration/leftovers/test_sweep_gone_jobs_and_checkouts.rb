# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/gone_jobs_kit"
require "fun_ci/leftovers/catalogue"
require "fun_ci/leftovers/sweep"

# `fun-ci prune --leftovers` removes what the dry run lists, each leftover by
# its own kind (acceptance-tests.md, AT-14.9): a gone job's run that a gone
# checkout recorded goes with that checkout's rows (AT-14.12, AT-14.15).
class TestSweepGoneJobsAndCheckouts < Minitest::Test
  include GoneJobsKit

  # The gone jobs made with the test's git, as the sweep makes each kind with the machine.
  GoneJobsWithGit = Data.define(:git)

  # Reopened rather than in Data.define's block, which mutineer would attribute to the test.
  class GoneJobsWithGit
    def new(machine) = FunCi::Leftovers::Kinds::GoneJobs.new(machine, git: git)
  end

  def setup
    make_repository_s_folder
    job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    repository_run("loading-each-file-first", project: gone_checkout, at: THREE_WEEKS_AGO)
    raw_outputs.write(db.last_insert_row_id, "output of a job run in a checkout that is gone\n")
  end

  def teardown = remove_repository_s_folder

  def test_should_name_the_gone_checkout_as_removed
    removed = sweep.removed.map(&:path)

    assert_includes removed, gone_checkout
  end

  def test_should_remove_as_many_bytes_as_the_dry_run_lists
    listed = FunCi::Leftovers::Catalogue.finding(machine(NOW), kinds: kinds).leftovers.sum(&:bytes)

    assert_equal listed, sweep.removed.sum(&:bytes)
  end

  def test_should_leave_no_job_run_of_a_checkout_the_gone_checkouts_take
    sweep

    assert_equal 0, db.get_first_value("SELECT COUNT(*) FROM job_runs")
  end

  def test_should_leave_no_job_run_of_a_gone_checkout_used_within_the_week
    stamp = (NOW - (3 * 86_400)).utc.iso8601
    db.execute("INSERT INTO pipeline_runs (project_path, status, created_at, updated_at) VALUES (?, 'completed', ?, ?)",
               [gone_checkout, stamp, stamp])
    sweep

    assert_equal 0, db.get_first_value("SELECT COUNT(*) FROM job_runs")
  end

  private

  def kinds = [GoneJobsWithGit.new(git: git_with), FunCi::Leftovers::Kinds::GoneCheckouts]
  def sweep = FunCi::Leftovers::Sweep.new(machine(NOW), kinds: kinds).remove { |step| step }
end
