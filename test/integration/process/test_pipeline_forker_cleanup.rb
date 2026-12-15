# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/git_project"
require_relative "../../support/process_deadline"
require "fun_ci/pipeline/pipeline_forker"
require "fun_ci/persistence/database"
require "fun_ci/persistence/leftover_sweeps"
require "fun_ci/persistence/state_dir"

# A background run starts the daily cleanup once its foreground stages are
# done (acceptance-tests.md, AT-14.19). Apart from test_pipeline_forker.rb,
# whose databases are freshly migrated and so start none, so that a mutant of
# the cleanup's start runs this file alone of the two.
class TestPipelineForkerCleanup < Minitest::Test
  include ProcessDeadline

  TWO_DAYS = 2 * 86_400

  # The run gets a state folder of its own, which the cleanup sweeps whole and
  # finds from the environment, as `fun-ci` does.
  def setup
    @dir = Dir.mktmpdir("pipeline-forker-cleanup")
    @state_home = ENV.fetch("XDG_STATE_HOME", nil)
    ENV["XDG_STATE_HOME"] = File.join(@dir, "state")
    @db_path = File.join(FunCi::Persistence::StateDir.path(ENV), "db.sqlite3")
    FunCi::Persistence::StateDir.prepare(File.dirname(@db_path))
    with_database { |db| db.execute("UPDATE leftover_sweeps SET claimed_at = claimed_at - ?", [TWO_DAYS]) }
    @project = GitProject.create
  end

  def teardown
    ENV["XDG_STATE_HOME"] = @state_home
    FileUtils.rm_rf(@dir)
    @project.remove
  end

  def test_should_finish_the_daily_cleanup_once_the_run_is_done
    @project.write_stage_scripts { "exit 0" }
    forked_to_the_end(@project.commit("Add stages"))

    tally = with_database { |db| FunCi::Persistence::LeftoverSweeps.new(db).last&.tally }

    refute_nil tally
  end

  private

  # Every process the run forks inherits a pipe this holds, whose end comes
  # when the last of them has exited; the run waits for its cleanup.
  def forked_to_the_end(sha)
    ended, held = IO.pipe
    Dir.chdir(@project.dir) do
      FunCi::Pipeline::PipelineForker.fork_pipeline(commit_hash: sha, branch: "main", db_path: @db_path)
    end
    held.close
    within_deadline { ended.read }
  end

  def with_database
    db = FunCi::Persistence::Database.connection(@db_path)
    FunCi::Persistence::Database.migrate!(db)
    yield db
  ensure
    db&.close
  end
end
