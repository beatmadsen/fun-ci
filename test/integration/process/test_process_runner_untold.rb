# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/open_descriptors"
require_relative "../../support/process_deadline"
require "fun_ci/pipeline/process_runner"

# A command that couldn't be started, or whose pid the caller failed to take
# (its record of the pid raised), leaves no command running, no child
# unreaped and no pipe open.
class TestProcessRunnerUntold < Minitest::Test
  include OpenDescriptors
  include ProcessDeadline

  class Host
    include FunCi::Pipeline::ProcessRunner
  end

  def setup = @dir = Dir.mktmpdir
  def teardown = FileUtils.rm_rf(@dir)

  def test_should_not_run_a_command_whose_pid_the_caller_failed_to_take
    start_untold("touch #{File.join(@dir, "ran")}")

    refute_path_exists File.join(@dir, "ran")
  end

  def test_should_reap_a_command_whose_pid_the_caller_failed_to_take
    pid = start_untold("true")

    assert_raises(Errno::ECHILD) { Process.wait(pid, Process::WNOHANG) }
  end

  def test_should_leave_no_pipe_open_when_the_caller_failed_to_take_the_pid
    assert_equal(0, descriptors_left_by { start_untold("true") })
  end

  def test_should_leave_no_pipe_open_when_the_command_could_not_be_started
    launch = FunCi::Pipeline::ProcessRunner::Launch.new(chdir: File.join(@dir, "gone"))

    assert_equal(0, descriptors_left_by { assert_raises(Errno::ENOENT) { Host.new.start_process("true", launch) } })
  end

  private

  # Answers the pid it was told.
  def start_untold(command)
    told = nil
    recording = ->(pid) { failing_to_record(told = pid) }
    assert_raises(IOError) { within_deadline { Host.new.start_process(command, &recording) } }
    told
  end

  def failing_to_record(_pid) = raise(IOError, "database is locked")
end
