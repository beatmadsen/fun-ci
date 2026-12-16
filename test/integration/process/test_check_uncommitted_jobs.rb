# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/git_project"
require "stringio"
require "fun_ci/setup/setup_checker"

# `fun-ci check` warns of a job script no commit holds as an executable file
# (AT-13.34): a job starts from a commit, so such a script never runs.
class TestCheckUncommittedJobs < Minitest::Test
  def setup
    @project = GitProject.create
  end

  def teardown = @project.remove

  def test_should_warn_of_a_job_script_no_commit_holds
    commit_kept_job
    @project.write(".fun-ci/daily/fresh.sh", "#!/bin/sh\nexit 0\n", mode: 0o755)

    code, output = check

    assert_equal 0, code
    assert_includes output, "Warning: .fun-ci/daily/fresh.sh is in no commit as an executable script, " \
                            "so no commit runs the job fresh: commit it"
  end

  def test_should_not_warn_of_a_job_script_a_commit_holds
    commit_kept_job
    _, output = check

    refute_includes output, "Warning"
  end

  def test_should_not_warn_where_no_commit_keeps_fun_ci
    @project.commit_empty("start")
    @project.write_stage_scripts { "exit 0" }
    @project.write(".fun-ci/daily/own.sh", "#!/bin/sh\nexit 0\n", mode: 0o755)

    code, output = check

    assert_equal 0, code
    refute_includes output, "own.sh is in no commit"
  end

  private

  def commit_kept_job
    @project.write_stage_scripts { "exit 0" }
    @project.write(".fun-ci/daily/kept.sh", "#!/bin/sh\nexit 0\n", mode: 0o755)
    @project.commit("start")
  end

  def check
    out = StringIO.new
    [FunCi::Setup::SetupChecker.run(project_root: @project.dir, stdout: out), out.string]
  end
end
