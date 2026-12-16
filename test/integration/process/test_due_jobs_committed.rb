# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/git_project"
require "fun_ci/pipeline/pipeline_forker"
require "fun_ci/persistence/database"
require "fun_ci/jobs/checkout"

# The jobs a run starts are the ones its commit holds (AT-13.34): an
# executable script no commit holds starts nothing.
class TestDueJobsCommitted < Minitest::Test
  # Keeps the names it is asked to start, and starts nothing.
  Starts = Struct.new(:names, :checkout) do
    def start(job, _commit, **) = names << job.name
  end

  def setup
    @dir = Dir.mktmpdir("due-jobs-committed")
    @db_path = File.join(@dir, "db.sqlite3")
    FunCi::Persistence::Database.connection(@db_path).tap { |db| FunCi::Persistence::Database.migrate!(db) }.close
    @project = GitProject.create
  end

  def teardown
    FileUtils.rm_rf(@dir)
    @project.remove
  end

  def test_should_start_no_job_whose_script_the_commit_lacks
    @project.write(".fun-ci/daily/kept.sh", "#!/bin/sh\n", mode: 0o755)
    sha = @project.commit("A daily job")
    @project.write(".fun-ci/daily/x.sh", "#!/bin/sh\n", mode: 0o755)

    assert_equal %w[kept], started(sha)
  end

  private

  def started(sha)
    starts = Starts.new([], FunCi::Jobs::Checkout.new(project: @project.dir, repository: "#{@project.dir}/.git"))
    Dir.chdir(@project.dir) do
      FunCi::Pipeline::PipelineForker.start_due_jobs(FunCi::Pipeline::Commit.new(sha: sha, branch: "main"),
                                                     @db_path, fork: starts)
    end
    starts.names
  end
end
