# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/pipeline/group_kill"

# Killing a stage's process group, and what left it. On macOS a member forking
# as the KILL arrives leaves a child in the group the signal missed (measured:
# under load a fetch's ssh outlived the kill, and a job's backgrounded
# subshell forked a child that kept the job's lock), so the group is killed
# again, a pause apart, while any member lives. Linux closes that race in
# fork, and its probe counts an unreaped zombie leader, as at an overrun, as
# a member (measured: a paused wait lasted 12.7 s), so there the rounds go
# back to back.
class TestGroupKill < Minitest::Test
  MACOS = FunCi::Pipeline::GroupKill::Patience::MACOS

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

    assert_equal [["TERM", -300], ["KILL", -300], ["KILL", -300], [:pause, MACOS.pause],
                  ["KILL", -300], [:pause, MACOS.pause]], signals.events
  end

  def test_should_keep_killing_a_group_that_lives_through_ten_seconds_of_pauses_on_macos
    signals = kill_group(never_gone)

    assert_operator signals.paused.sum, :>=, 10
  end

  def test_should_kill_a_group_that_lives_again_without_a_pause_elsewhere
    signals = kill_group(never_gone, platform: "x86_64-linux")

    assert_equal 0, signals.paused.sum
  end

  def test_should_give_up_on_a_group_that_lives_after_ten_rounds_elsewhere
    signals = kill_group(never_gone, platform: "aarch64-linux-musl")

    assert_equal 2 + 10, signals.sent.size
  end

  # On macOS a group left with only zombies answers the probe with EPERM.
  def test_should_count_a_group_of_zombies_as_gone
    signals = Signals.new([])
    signals.define_singleton_method(:probe) { raise Errno::EPERM }
    kill_group(signals)

    assert_equal [["TERM", -300], ["KILL", -300]], signals.sent
  end

  def test_should_give_up_on_a_group_that_never_goes_on_macos
    signals = kill_group(never_gone)

    assert_equal 2 + 1000, signals.sent.size
  end

  private

  def kill_group(signals, escaped: [], platform: "arm64-darwin24")
    patience = FunCi::Pipeline::GroupKill::Patience.for(platform).with(sleeper: signals.method(:pause))
    FunCi::Pipeline::GroupKill.kill(300, escaped, signal: signals, patience: patience)
    signals
  end

  def never_gone
    signals = Signals.new([])
    signals.define_singleton_method(:probe) { true }
    signals
  end
end
