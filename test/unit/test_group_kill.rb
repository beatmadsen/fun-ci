# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/pipeline/group_kill"

# Killing a stage's process group, and what left it. A member forking as the
# KILL arrives leaves a child in the group the signal missed (measured: under
# load a fetch's ssh outlived the kill, and a job's backgrounded subshell
# forked a child that kept the job's lock), so the group is killed again, a
# pause apart, while any member lives.
class TestGroupKill < Minitest::Test
  # Answers each probe of the group (signal 0) from `alive`, in turn, and
  # records every other signal, and every pause, in the order they came.
  class Signals
    attr_reader :events

    def initialize(alive)
      @alive = alive
      @events = []
    end

    def call(signal, target)
      return probe if signal.is_a?(Integer)

      @events << [signal, target]
    end

    def pause(seconds) = @events << [:pause, seconds]

    def sent = @events.reject { |event| event.first == :pause }

    def paused = @events.select { |event| event.first == :pause }.map(&:last)

    private

    def probe
      raise Errno::ESRCH if @alive.empty?

      @alive.shift || raise(Errno::ESRCH)
    end
  end

  def test_should_send_term_then_kill_to_the_group_and_what_left_it
    signals = kill_group(Signals.new([]), escaped: [-320])

    assert_equal [["TERM", -300], ["TERM", -320], ["KILL", -300], ["KILL", -320]], signals.sent
  end

  def test_should_kill_the_group_again_while_a_member_lives
    signals = kill_group(Signals.new([true]))

    assert_equal [["TERM", -300], ["KILL", -300], ["KILL", -300]], signals.sent
  end

  # A member killed as it forks dies only once it runs again; the pause gives
  # it the time, which back-to-back rounds didn't on a starved machine.
  def test_should_pause_after_each_kill_of_a_group_that_still_lives
    signals = kill_group(Signals.new([true, true]))

    assert_equal [["TERM", -300], ["KILL", -300], ["KILL", -300], [:pause, FunCi::Pipeline::GroupKill::PAUSE],
                  ["KILL", -300], [:pause, FunCi::Pipeline::GroupKill::PAUSE]], signals.events
  end

  def test_should_keep_killing_a_group_that_lives_through_ten_seconds_of_pauses
    signals = kill_group(never_gone)

    assert_operator signals.paused.sum, :>=, 10
  end

  # On macOS a group left with only zombies answers the probe with EPERM.
  def test_should_count_a_group_of_zombies_as_gone
    signals = Signals.new([])
    signals.define_singleton_method(:probe) { raise Errno::EPERM }
    kill_group(signals)

    assert_equal [["TERM", -300], ["KILL", -300]], signals.sent
  end

  def test_should_give_up_on_a_group_that_never_goes
    signals = kill_group(never_gone)

    assert_equal 2 + FunCi::Pipeline::GroupKill::ROUNDS, signals.sent.size
  end

  private

  def kill_group(signals, escaped: [])
    FunCi::Pipeline::GroupKill.kill(300, escaped, signal: signals, pause: signals.method(:pause))
    signals
  end

  def never_gone
    signals = Signals.new([])
    signals.define_singleton_method(:probe) { true }
    signals
  end
end
