# frozen_string_literal: true

require_relative "../test_helper"
require "stringio"
require "fun_ci/pipeline/process_runner"

# How ProcessRunner ends a command it started: what it does to the command's
# process group (AT-14.8), when it reaps the group's leader, and how long it
# waits for the leader, with the leader, its output and the group's end
# stood in for. That a real member dies, and a real session's process stays,
# is in test_process_runner_leftovers.rb.
class TestProcessRunnerEnds < Minitest::Test
  Host = Class.new { include FunCi::Pipeline::ProcessRunner }
  STATUS = FakeStatus.new(true, 0)

  # Stands in for the command's leader (Pipeline::Leader) and its group's
  # end (GroupEnd), keeping in `events` what was done to them, in order. A
  # leader still running answers #ended only once claimed for an overrun, as
  # the real one does; a wait on it fails after LIMIT instead of hanging.
  class Command
    LIMIT = 30

    attr_reader :events

    def initialize(running:)
      @running = running
      @claimed = Queue.new
      @events = []
    end

    def pid = 4242
    def ended = @running ? claimed : STATUS
    def finished(pid) = @events << [:finished, pid]
    def overran(pid) = @events << [:overran, pid]

    def claim_overrun
      @claimed.close
      nil
    end

    def reap
      @events << :reaped
      STATUS
    end

    private

    def claimed
      @claimed.pop(timeout: LIMIT)
      ::Kernel.raise("waited on a leader that never ended") unless @claimed.closed?
    end
  end

  def test_should_end_the_rest_of_the_group_of_a_command_that_finished
    command = Command.new(running: false)
    await(command, StringIO.new("printed"))

    assert_equal [[:finished, 4242]], command.events
  end

  # A leader that has ended while a process it started holds its output.
  def test_should_reap_the_leader_of_a_command_over_budget_only_after_killing_its_group
    command = Command.new(running: false)
    IO.pipe { |reader, _held_open| await(command, reader, budget: 0.05) }

    assert_equal [[:overran, 4242], :reaped], command.events
  end

  # Its output is closed at once, and it runs on until claimed for the overrun.
  def test_should_hold_a_leader_that_closed_its_output_to_its_budget
    _, status, over = await(Command.new(running: true), StringIO.new, budget: 0.05)

    assert_equal [nil, true], [status, over]
  end

  private

  def await(command, reader, budget: 30)
    started = FunCi::Pipeline::ProcessRunner::Started.new(leader: command, reader: reader)
    launch = FunCi::Pipeline::ProcessRunner::Launch.new(group_end: command, drain: 0)
    Host.new.await_process(started, budget, launch: launch)
  end
end
