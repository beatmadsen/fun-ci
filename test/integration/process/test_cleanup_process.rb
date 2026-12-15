# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/process_deadline"
require "fun_ci/leftovers/cleanup_process"

# The daily cleanup's process as DailyStart starts, waits for and stops it
# (acceptance-tests.md, AT-14.19): in a group of its own, and its group killed
# when it runs past the watchdog's limit.
class TestCleanupProcess < Minitest::Test
  include ProcessDeadline

  def setup
    @process = FunCi::Leftovers::CleanupProcess.new
    @pids = []
  end

  def teardown
    @pids.each { |pid| stop(pid) }
  end

  def test_should_start_it_leading_a_group_of_its_own
    pid = spawned("sleep", "30")

    assert_equal pid, Process.getpgid(pid)
  end

  def test_should_answer_that_it_ended_within_the_limit
    pid = spawned("true")
    ended = @process.ended_within?(pid, 5)
    @pids.delete(pid)

    assert ended
  end

  # Sleeps shortly, so a wait that never gives up fails inside mutineer's cap.
  def test_should_answer_that_it_runs_on_past_the_limit
    pid = spawned("sleep", "3")

    refute @process.ended_within?(pid, 0)
  end

  def test_should_stop_it_when_its_group_is_killed
    pid = spawned("sleep", "30")
    within_deadline { @process.kill_group(pid) }
    @pids.delete(pid)

    assert_raises(Errno::ESRCH) { Process.kill(0, pid) }
  end

  private

  def spawned(*command) = @process.spawn(command).tap { |pid| @pids << pid }

  def stop(pid)
    Process.kill("KILL", -pid)
    Process.wait(pid)
  rescue Errno::ESRCH, Errno::ECHILD, Errno::EPERM
    nil
  end
end
