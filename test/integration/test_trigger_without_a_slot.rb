# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/trigger_test_kit"
require "fun_ci/persistence/database"
require "fun_ci/persistence/pipeline_recorder"

# A run whose worktree can't be checked out (acceptance-tests.md, AT-1.19)
# fails, its status following from its lint and build rows, recorded failed,
# and names no process.
class TestTriggerWithoutASlotPersistence < Minitest::Test
  include FunCiTestProject
  include DatabaseTestSetup
  include TriggerTestKit

  # A workspace whose check-out fails as git made it fail.
  RefusingWorkspace = Class.new do
    def acquire(_sha) = raise(FunCi::Pipeline::Worktrees::GitError, "git worktree add: fatal: unable to read tree")
  end

  def setup = setup_test_db
  def teardown = teardown_test_db

  def test_should_record_the_run_failed
    without_a_slot

    assert_equal "failed", stored_run[:status]
  end

  def test_should_record_lint_and_build_failed
    without_a_slot

    assert_equal [%w[build failed], %w[lint failed]],
                 @db.execute("SELECT stage, status FROM stage_jobs ORDER BY stage")
  end

  def test_should_forget_the_trigger_s_process
    without_a_slot

    assert_nil stored_run[:trigger_pid]
  end

  private

  def without_a_slot
    in_project do |dir|
      build_trigger(dir, workspace: RefusingWorkspace.new, recorder: FunCi::Persistence::DbRecorder.new(@db)).run
    end
  end

  def stored_run = FunCi::Persistence::PipelineRun.find_by_commit(@db, "abc1234").first
end
