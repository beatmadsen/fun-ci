# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/gone_jobs_kit"
require "fun_ci/leftovers/kinds/legacy_folders"
require "fun_ci/leftovers/sweep"

# `fun-ci prune --leftovers` sweeps a job no checkout has and the folder fun-ci
# before 2.4 kept in the repository through their kinds (acceptance-tests.md,
# AT-14.9, AT-14.12 and AT-14.14).
class TestSweepJobsAndFolders < Minitest::Test
  include GoneJobsKit

  # A kind made with the test's git, as the sweep makes each kind with the machine.
  KindWithGit = Data.define(:kind, :git)

  # Reopened rather than in Data.define's block, which mutineer would attribute to the test.
  class KindWithGit
    def new(machine) = kind.new(machine, git: git)
  end

  def setup = make_repository_s_folder
  def teardown = remove_repository_s_folder

  def test_should_remove_a_gone_job_and_the_folder_fun_ci_kept_in_the_repository
    lock = job_lock("loading-each-file-first", taken_at: THREE_WEEKS_AGO)
    legacy = File.join(@repository, "fun-ci")
    FileUtils.mkdir_p(File.join(legacy, "jobs"))
    File.write(File.join(legacy, "jobs", "prototype.lock"), "")

    sweep(git_with)

    assert_equal [false, false], [File.exist?(lock), File.exist?(legacy)]
  end

  private

  def sweep(git)
    kinds = [FunCi::Leftovers::Kinds::GoneJobs, FunCi::Leftovers::Kinds::LegacyFolders]
    sweep = FunCi::Leftovers::Sweep.new(machine(NOW), kinds: kinds.map { |kind| KindWithGit.new(kind: kind, git: git) })
    sweep.remove { |step| step }
  end
end
