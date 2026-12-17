# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/evidence/command_end"

# When an extractor command's process group is killed (AT-14.8): as soon as
# the wait for the command returns, before the drain; and when its reading
# stops it, only until then, since the group's id may be another's after.
# The command is stood in for. That a real member dies is in
# test_evidence_command_runner.rb.
class TestCommandEnd < Minitest::Test
  # Stands in for the command: what waits for it (reaping it as it ends, as
  # Process.detach's thread does), what reads its stdout and what kills its
  # group, keeping in `events` what happened, in order.
  class Command
    attr_reader :events

    def initialize(ends_in_time:)
      @ends_in_time = ends_in_time
      @events = []
    end

    def pid = 4242

    def join(_seconds)
      return unless @ends_in_time

      reap
      self
    end

    def value
      reap
      FakeStatus.new(true, 0)
    end

    def finish(_drain)
      @events << :drained
      "printed"
    end

    def kill(pid) = @events << [:killed, pid]

    private

    def reap
      @events << :reaped unless @events.include?(:reaped)
    end
  end

  IN_A_SECOND = ->(waiter) { waiter.join(1) }

  def test_should_kill_the_rest_of_the_group_before_the_drain_once_the_command_has_ended
    assert_equal [:reaped, [:killed, 4242], :drained], ended(Command.new(ends_in_time: true))
  end

  def test_should_kill_the_group_before_waiting_for_a_command_the_time_ran_out_on
    assert_equal [[:killed, 4242], :reaped, :drained], ended(Command.new(ends_in_time: false))
  end

  def test_should_kill_the_group_for_a_stop_asked_for_before_the_group_has_ended
    command = Command.new(ends_in_time: true)
    command_end(command).stop

    assert_equal [[:killed, 4242]], command.events
  end

  # As a process in a session of its own printing past the limit during the drain.
  def test_should_send_no_kill_for_a_stop_asked_for_once_the_group_has_ended
    command = Command.new(ends_in_time: true)
    command_end(command).tap { |ending| ending.await(command, IN_A_SECOND, 1) }.stop

    assert_equal [:reaped, [:killed, 4242], :drained], command.events
  end

  private

  def command_end(command) = FunCi::Evidence::CommandEnd.new(command, command.method(:kill))

  def ended(command)
    command_end(command).await(command, IN_A_SECOND, 1)
    command.events
  end
end
