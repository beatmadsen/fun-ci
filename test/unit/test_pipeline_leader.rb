# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/pipeline/leader"

# When a command's group leader is reaped, with Process.waitpid2 stood in
# for: as it ends, unless it was claimed for an overrun first, and then only
# when the caller reaps it after the kill (AT-14.8). That a real leader's
# group keeps its id until the kill is in test_process_runner_leftovers.rb.
class TestPipelineLeader < Minitest::Test
  STATUS = FakeStatus.new(true, 0)
  ENDED = [4242, STATUS].freeze
  NOHANG = Process::WNOHANG

  # Answers each wait from a script (nil: still running), keeping each
  # [pid, flags] asked; a wait past the script fails, so a loop can't run on.
  class Waits
    attr_reader :calls

    def initialize(*answers)
      @answers = answers
      @calls = []
    end

    def call(pid, flags)
      @calls << [pid, flags]
      raise "waited past the script" if @answers.empty?

      @answers.shift
    end
  end

  def test_should_answer_the_status_once_the_leader_has_ended
    assert_equal STATUS, leader(Waits.new(nil, ENDED)).ended
  end

  def test_should_never_block_while_asking_whether_the_leader_has_ended
    waits = Waits.new(nil, ENDED)
    leader(waits).ended

    assert_equal [[4242, NOHANG], [4242, NOHANG]], waits.calls
  end

  def test_should_answer_nothing_and_reap_nothing_once_claimed_for_an_overrun
    claimed = leader(Waits.new).tap(&:claim_overrun)

    assert_nil claimed.ended
  end

  def test_should_not_claim_a_leader_reaped_already
    reaped = leader(Waits.new(ENDED)).tap(&:ended)

    assert_equal STATUS, reaped.claim_overrun
  end

  def test_should_wait_for_a_claimed_leader_when_the_caller_reaps_it
    waits = Waits.new(ENDED)
    leader(waits).tap(&:claim_overrun).reap

    assert_equal [[4242, 0]], waits.calls
  end

  def test_should_answer_a_reaped_leader_s_status_without_waiting_again
    reaped = leader(Waits.new(ENDED)).tap(&:ended)

    assert_equal STATUS, reaped.reap
  end

  private

  def leader(waits) = FunCi::Pipeline::Leader.new(4242, wait: waits)
end
