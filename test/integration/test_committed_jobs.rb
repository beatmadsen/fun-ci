# frozen_string_literal: true

require_relative "../test_helper"
require "fileutils"
require "tmpdir"
require "fun_ci/jobs/committed"

# A commit's jobs are the scripts it holds (AT-13.34); a project that keeps
# .fun-ci/ out of git, or a commit git can't read, has the project's own, as
# its stages do.
class TestCommittedJobs < Minitest::Test
  BLOB = "1a2485251c33a70432394c93fb89330ef214bfc9"

  def setup
    @project = Dir.mktmpdir("committed-jobs")
    script = File.join(@project, ".fun-ci/daily/own.sh")
    FileUtils.mkdir_p(File.dirname(script))
    File.write(script, "#!/bin/sh\n")
    File.chmod(0o755, script)
  end

  def teardown = FileUtils.rm_rf(@project)

  def test_should_have_the_project_s_own_jobs_when_the_commit_keeps_no_fun_ci_folder
    assert_equal %w[own], job_names("")
  end

  def test_should_have_the_project_s_own_jobs_when_git_can_t_read_the_commit
    assert_equal %w[own], job_names(nil)
  end

  def test_should_count_a_committed_link_as_an_executable_script
    assert_equal %w[linked], job_names("120000 blob #{BLOB}\t.fun-ci/daily/linked.sh\0")
  end

  def test_should_leave_out_a_script_in_a_folder_below_its_cadence_s
    assert_empty job_names("100755 blob #{BLOB}\t.fun-ci/daily/deeper/nested.sh\0")
  end

  private

  def job_names(tree)
    FunCi::Jobs::Committed.new(@project, runner: ->(_project, _rev) { tree }).jobs("HEAD").map(&:name)
  end
end
