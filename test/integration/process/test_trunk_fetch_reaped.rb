# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/trunk_repos"
require "fun_ci/persistence/database"
require "fun_ci/persistence/pipeline_recorder"
require "fun_ci/pipeline/trunk_run"
require "fun_ci/trunk/checker"

# The group id a run records for its fetch stays the fetch's until the run
# forgets it: the fetch's shell, its leader, is reaped only after that.
class TestTrunkFetchReaped < Minitest::Test
  include DatabaseTestSetup

  # A run's recorder that notes, as the run forgets its fetch's group, the
  # group the run names and whether that id is still the fetch's zombie.
  class Noting < FunCi::Persistence::DbRecorder
    attr_reader :forgetting

    def forget_trunk_fetch(&)
      named = TestTrunkFetchReaped.fetch_group(@db, pipeline_run_id)
      @forgetting = [named, `ps -o stat= -p #{named}`.start_with?("Z")]
      super
    end
  end

  def self.fetch_group(db, run_id) = db.get_first_value("SELECT fetch_pgid FROM pipeline_runs WHERE id = ?", [run_id])

  def setup
    setup_test_db
    @repos = TrunkRepos.create
    @recorder = Noting.new(@db)
    @recorder.create_run(commit_hash: "abc1234", branch: "main", project_path: @repos.project)
  end

  def teardown
    @repos.remove
    teardown_test_db
  end

  def test_should_name_the_fetch_s_zombie_until_the_run_forgets_its_group
    finish_a_check

    assert @recorder.forgetting.last
  end

  def test_should_name_no_group_once_the_check_is_finished
    finish_a_check

    assert_nil TestTrunkFetchReaped.fetch_group(@db, @recorder.pipeline_run_id)
  end

  def test_should_free_the_fetch_s_process_once_the_check_is_finished
    finish_a_check

    assert_raises(Errno::ESRCH) { Process.kill(0, @recorder.forgetting.first) }
  end

  private

  def finish_a_check
    sha = @repos.work("shared.txt" => "one\ntwo\nTHREE\n")
    checker = FunCi::Trunk::Checker.for(@repos.project, env: {})
    FunCi::Pipeline::TrunkRun.start(checker, sha, @recorder).finish(@recorder)
  end
end
