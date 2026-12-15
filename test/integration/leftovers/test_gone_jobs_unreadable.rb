# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/gone_jobs_kit"
require_relative "../../support/refusing_disk"

# A checkout under an empty folder (a mount point whose disk is away), or
# one fun-ci can't stat, is not gone, so Kinds::GoneCheckouts leaves its job
# runs and a gone job counts them as its own (acceptance-tests.md, AT-14.12).
class TestGoneJobsUnreadable < Minitest::Test
  include GoneJobsKit

  def setup = make_repository_s_folder
  def teardown = remove_repository_s_folder

  def test_should_count_a_run_of_a_checkout_under_an_empty_folder
    job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    away = File.join(@tmp, "mnt").tap { |dir| FileUtils.mkdir_p(dir) }
    repository_run("loading-each-file-first", project: File.join(away, "app"), at: THREE_WEEKS_AGO)

    assert_match(/, 1 job run\z/, leftovers(git_with).first.reason)
  end

  def test_should_count_a_run_of_a_checkout_it_can_t_stat
    job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    repository_run("loading-each-file-first", project: gone_checkout, at: THREE_WEEKS_AGO)

    assert_match(/, 1 job run\z/, leftovers(git_with, disk: RefusingDisk.new(gone_checkout)).first.reason)
  end
end
