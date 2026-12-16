# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/git_project"
require "fun_ci/jobs/committed"

# A commit's jobs are the executable scripts it holds (AT-13.34), read from
# git: an executable script the commit doesn't hold is no job of it.
class TestCommittedJobsGit < Minitest::Test
  SCRIPT = "#!/bin/sh\n"

  def setup
    @project = GitProject.create
  end

  def teardown = @project.remove

  def test_should_list_the_executable_scripts_the_commit_holds_and_no_untracked_one
    @project.write(".fun-ci/daily/held.sh", SCRIPT, mode: 0o755)
    @project.write(".fun-ci/weekly/plain.sh", SCRIPT)
    sha = @project.commit("jobs")
    @project.write(".fun-ci/daily/untracked.sh", SCRIPT, mode: 0o755)

    assert_equal %w[held], job_names(@project.dir, sha)
  end

  def test_should_read_a_subfolder_project_s_own_fun_ci_folder
    @project.write("app/.fun-ci/daily/inner.sh", SCRIPT, mode: 0o755)
    @project.write(".fun-ci/daily/outer.sh", SCRIPT, mode: 0o755)
    sha = @project.commit("two projects")

    assert_equal %w[inner], job_names(File.join(@project.dir, "app"), sha)
  end

  def test_should_list_nothing_quietly_for_a_commit_git_can_t_read
    assert_nil FunCi::Jobs::Committed.tree(@project.dir, "no-such-commit")
  end

  private

  def job_names(project, sha) = FunCi::Jobs::Committed.new(project).jobs(sha).map(&:name)
end
