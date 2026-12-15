# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/trigger_test_kit"

# A run whose worktree can't be made or checked out (acceptance-tests.md,
# AT-1.19) fails: lint and build are recorded failed, never run, with git's
# message as their evidence, and the trigger says why in one line on stderr,
# with no backtrace, and exits non-zero.
class TestTriggerWithoutASlot < Minitest::Test
  include FunCiTestProject
  include TriggerTestKit

  GIT_SAYS = "git worktree add --detach --force /x/slot-0 abc1234: Preparing worktree (detached HEAD abc1234)\n" \
             "fatal: unable to read tree (abc1234)\n"

  # A workspace whose check-out fails as git or the disk made it fail.
  RefusingWorkspace = Data.define(:error) do
    def acquire(_sha) = raise(error)
  end

  # A stderr that is a pipe nobody reads any more, as a background run's may be.
  ClosedPipe = Class.new { def puts(*) = raise(Errno::EPIPE) }

  def setup = @recorder = FakeRecorder.new

  def test_should_exit_non_zero
    assert_equal 1, without_a_slot.exit_code
  end

  def test_should_say_why_in_one_line_on_stderr
    assert_equal "fun-ci: abc1234 failed, as its worktree couldn't be checked out: " \
                 "git worktree add --detach --force /x/slot-0 abc1234: Preparing worktree (detached HEAD abc1234) " \
                 "fatal: unable to read tree (abc1234)\n", without_a_slot.stderr
  end

  def test_should_say_why_when_the_disk_refused_the_slot
    outcome = without_a_slot(Errno::ENOSPC.new("/state/projects/app/worktrees/slot-0.lock"))

    assert_equal "fun-ci: abc1234 failed, as its worktree couldn't be checked out: " \
                 "No space left on device - /state/projects/app/worktrees/slot-0.lock\n", outcome.stderr
  end

  def test_should_record_lint_and_build_failed
    without_a_slot
    stages = @recorder.calls.select { |call| %i[start_stage end_stage].include?(call.first) }

    assert_equal [[:start_stage, "lint"], [:end_stage, 1, "failed"],
                  [:start_stage, "build"], [:end_stage, 2, "failed"]], stages
  end

  def test_should_keep_the_reason_as_the_evidence_of_lint_and_build
    without_a_slot(Errno::ENOSPC.new("slot-0.lock"))

    reason = "its worktree couldn't be checked out: No space left on device - slot-0.lock"

    assert_equal [FunCi::Evidence::Document.unrun(reason)] * 2, @recorder.kept_evidence
  end

  def test_should_say_its_process_is_done
    without_a_slot

    assert_equal [:foreground_done], @recorder.calls.last
  end

  def test_should_record_the_stages_once_the_trunk_check_is_recorded
    without_a_slot(trunk: FakeTrunk.new(FunCi::Trunk::Merge.clean(ahead: 1, behind: 0)))
    kinds = @recorder.calls.map(&:first)

    assert_operator kinds.index(:trunk_checked), :<, kinds.index(:start_stage)
  end

  def test_should_run_no_stage
    runner = scripted_runner
    without_a_slot(command_runner: runner)

    assert_empty runner.commands
  end

  def test_should_launch_no_slow_suite
    launched = []
    without_a_slot(background_launcher: ->(**args) { launched << args })

    assert_empty launched
  end

  def test_should_exit_non_zero_when_stderr_is_closed
    exit_code = in_project do |dir|
      io = FunCi::Pipeline::Io.new(stdout: StringIO.new, stderr: ClosedPipe.new)
      build_trigger(dir, io: io, workspace: RefusingWorkspace.new(git_error), recorder: @recorder).run
    end

    assert_equal 1, exit_code
  end

  private

  def git_error = FunCi::Pipeline::Worktrees::GitError.new(GIT_SAYS)

  def without_a_slot(error = git_error, **seams)
    run_in_project(workspace: RefusingWorkspace.new(error), recorder: @recorder, **seams)
  end
end
