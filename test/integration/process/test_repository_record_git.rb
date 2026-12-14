# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/git_project"
require_relative "../../support/trigger_test_kit"
require "fun_ci/pipeline/workspaces"
require "fun_ci/leftovers/trace"

# A project folder names its repository before fun-ci locks anything in it
# (AT-14.2), and a folder without its record, as fun-ci 2.5.0 left them, is
# traced through the worktree git made in it. The record's own rules are
# test_repository_record's, the trace's test_trace's, and a job's record
# test_job_fork's.
class TestRepositoryRecordGit < Minitest::Test
  include TriggerTestKit

  def setup
    @project = GitProject.create
    @folder = FunCi::Pipeline::Worktrees.new(@project.dir).folder
  end

  def teardown = @project.remove

  def test_should_record_the_repository_once_the_pool_takes_a_slot
    slot_taken

    assert_equal @project.common_dir, FunCi::Pipeline::RepositoryRecord.read(@folder)
  end

  def test_should_trace_the_repository_through_a_slot_once_its_record_is_gone
    slot_taken
    File.delete(File.join(@folder, "repository"))

    assert_equal @project.common_dir, FunCi::Leftovers::Trace.repository(@folder)
  end

  # A root commit's run takes no slot, but its slow suite takes its branch's turn.
  def test_should_record_the_repository_for_a_run_that_takes_no_slot
    @project.write_stage_scripts { "true" }
    @project.commit("Stages")
    build_trigger(@project.dir, sha: FunCi::Pipeline::Workspaces::NULL_SHA, slow_turns: nil,
                                command_runner: scripted_runner).run

    assert_equal @project.common_dir, FunCi::Pipeline::RepositoryRecord.read(@folder)
  end

  private

  def slot_taken
    sha = @project.commit_empty("first")
    FunCi::Pipeline::Workspaces.for(@project.dir, sha).acquire(sha).release
  end
end
