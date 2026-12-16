# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/job_run_kit"

# A job runs its branch's head as git has it when the job starts, waited or
# not, and records that commit; on a detached HEAD, or once its branch is
# gone, it runs the commit that started it (AT-13.35).
class TestJobRunHead < Minitest::Test
  include JobRunKit

  LATER = NOW + 600
  HEAD = "b" * 40

  def test_should_run_its_branch_s_head_once_its_turn_has_come
    @worktrees.head_of("main", HEAD)
    start_on("main", at: LATER)

    assert_equal [HEAD], checked_out_shas
  end

  def test_should_record_the_commit_its_turn_runs
    @worktrees.head_of("main", HEAD)
    start_on("main", at: LATER)

    assert_equal HEAD, latest[:commit_hash]
  end

  def test_should_run_its_branch_s_head_when_it_starts_at_once
    @worktrees.head_of("main", HEAD)
    start_on("main", at: NOW)

    assert_equal [HEAD], checked_out_shas
  end

  def test_should_record_the_commit_it_runs_when_it_starts_at_once
    @worktrees.head_of("main", HEAD)
    start_on("main", at: NOW)

    assert_equal HEAD, latest[:commit_hash]
  end

  def test_should_run_the_commit_that_started_it_when_its_branch_is_gone
    start_on("main", at: LATER)

    assert_equal [SHA], checked_out_shas
  end

  # A detached HEAD's runs are kept on the branch "detached", which a real
  # branch may be named too.
  def test_should_run_the_commit_that_started_it_on_a_detached_head
    @worktrees.head_of(FunCi::Pipeline::Commit::DETACHED, HEAD)
    start_on("", at: LATER)

    assert_equal [SHA], checked_out_shas
  end

  private

  def start_on(branch, at:)
    seams = FunCi::Pipeline::Seams.new(command_runner: ->(_cmd) { PASSED }, stage_dir: -> { FakeStageDir.new },
                                       environment: {}, clock: -> { 0 })
    FunCi::Jobs::JobRun.new(job, FunCi::Pipeline::Commit.new(sha: SHA, branch: branch), site, seams).start(at: at)
  end

  def checked_out_shas = @worktrees.checked_out.map(&:last)
end
