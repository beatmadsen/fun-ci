# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/job_run_kit"

# A job runs its script from the commit it runs, or nothing when that commit
# keeps .fun-ci/ without it (acceptance-tests.md, AT-13.34).
class TestJobRunScript < Minitest::Test
  include JobRunKit

  def test_should_run_nothing_when_the_commit_keeps_fun_ci_without_the_job_s_script
    commit_a_config("")
    commands = []
    run_job(runner: recording(commands))

    assert_empty commands
  end

  def test_should_record_cancelled_a_job_its_commit_lacks
    commit_a_config("")
    run_job

    assert_equal "cancelled", latest[:status]
  end

  def test_should_keep_that_the_commit_holds_no_script_as_why_the_job_did_not_run
    commit_a_config("")
    run_job

    assert_equal FunCi::Evidence::Document.unrun("aaaaaaa holds no .fun-ci/daily/mutation.sh"),
                 FunCi::Evidence::Document.from_json(latest[:evidence])
  end

  def test_should_run_nothing_when_the_commit_s_copy_is_not_executable
    File.chmod(0o644, commit_a_copy_of_the_script)
    commands = []
    run_job(runner: recording(commands))

    assert_empty commands
  end

  def test_should_keep_that_the_commit_s_copy_is_not_executable_as_why_the_job_did_not_run
    File.chmod(0o644, commit_a_copy_of_the_script)
    run_job

    assert_equal FunCi::Evidence::Document.unrun("aaaaaaa holds .fun-ci/daily/mutation.sh, not executable"),
                 FunCi::Evidence::Document.from_json(latest[:evidence])
  end
end
