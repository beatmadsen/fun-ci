# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/gone_jobs_kit"

# A job whose script no checkout of the repository and no local branch's head
# has is a leftover once nobody has taken it for two weeks (acceptance-tests.md,
# AT-14.12). Removal: test_gone_jobs_removal.rb.
class TestGoneJobs < Minitest::Test
  include GoneJobsKit

  def setup = make_repository_s_folder
  def teardown = remove_repository_s_folder

  def test_should_list_the_lock_of_a_job_no_checkout_or_branch_has
    lock = job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)

    assert_equal [lock], leftovers(git_with).map(&:path)
  end

  # The checkout is on an old branch, and the job is on main.
  def test_should_not_list_a_job_a_branch_head_still_has
    job_lock("unreal", taken_at: THREE_WEEKS_AGO)

    assert_empty leftovers(git_with(branch_jobs: ["unreal"]))
  end

  def test_should_not_list_a_job_a_checkout_has
    job_lock("browser-checks", taken_at: THREE_WEEKS_AGO)

    assert_empty leftovers(git_with)
  end

  def test_should_not_list_one_taken_within_two_weeks
    job_lock("loading-each-file-first", taken_at: NOW - (13 * 86_400))

    assert_empty leftovers(git_with)
  end

  def test_should_not_list_one_untaken_for_exactly_two_weeks
    job_lock("loading-each-file-first", taken_at: NOW - (14 * 86_400))

    assert_empty leftovers(git_with)
  end

  def test_should_not_list_a_job_in_a_folder_traced_to_no_repository
    job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    File.write(File.join(folder, "repository"), "/elsewhere/.git\n")

    assert_empty leftovers(git_with)
  end

  # A gone repository's folder goes whole, as Kinds::GoneRepositories decides.
  def test_should_not_list_a_job_of_a_repository_that_is_gone
    job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    FileUtils.rm_rf(@repository)

    assert_empty leftovers(git_with)
  end

  def test_should_count_its_lock_in_its_size
    File.write(job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO), "x" * 20_000)
    File.utime(THREE_WEEKS_AGO, THREE_WEEKS_AGO, File.join(folder, "jobs", "loading-each-file-first.lock"))

    assert_operator leftovers(git_with).first.bytes, :>=, 20_000
  end

  def test_should_never_list_a_link_in_jobs
    job_lock("smac-to-java", taken_at: THREE_WEEKS_AGO)
    File.symlink(@tmp, File.join(folder, "jobs", "smac-to-java"))

    assert_empty leftovers(git_with)
  end

  def test_should_list_a_job_s_worktree_at_the_worktree
    job_lock("prototype", taken_at: THREE_WEEKS_AGO)
    worktree = job_worktree("prototype")

    assert_equal [worktree], leftovers(git_with).map(&:path)
  end

  def test_should_give_the_count_of_its_job_runs
    job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    job_run("loading-each-file-first")
    job_run("loading-each-file-first")

    assert_equal "a job no checkout or branch has, untaken since 2026-11-23, 2 job runs",
                 leftovers(git_with).first.reason
  end
end
