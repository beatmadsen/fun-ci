# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/trunk/fetch"

# How a fetch ended, from the line its shell says and what it printed, over
# pipes this test writes, with what ends its group recorded
# (Trunk::FetchEnding). test/integration/process/test_fetch_ending_shell.rb
# has a real shell say it.
class TestFetchEnding < Minitest::Test
  RUNNER = FunCi::Pipeline::ProcessRunner
  SHELL = 4545
  NEVER = ->(*) { false }

  Leader = Data.define(:pid)

  # Records what it was asked to end.
  class GroupEnds
    attr_reader :calls

    def initialize = @calls = []
    def finished(pid) = @calls << [:finished, pid]
    def overran(pid) = @calls << [:overran, pid]
  end

  # The fetch's output, and the pipe its shell says its code on: the ends
  # FetchEnding reads, and the ends this test writes.
  Pipes = Data.define(:printed, :prints, :status, :says) do
    def self.open = new(*IO.pipe, *IO.pipe)
  end

  def setup
    @group_ends = GroupEnds.new
    @pipes = Pipes.open
  end

  def teardown = [@pipes.prints, @pipes.says].each { |io| io.close unless io.closed? }

  def test_should_give_the_exit_code_the_shell_said
    assert_equal 128, ending_after("fatal: no remote\n", "128\n").code
  end

  def test_should_keep_what_the_fetch_printed_before_its_shell_said
    assert_equal "fatal: no remote\n", ending_after("fatal: no remote\n", "128\n").output
  end

  def test_should_end_what_is_left_of_the_group_once_the_shell_said
    ending_after("", "0\n")

    assert_equal [[:finished, SHELL]], @group_ends.calls
  end

  def test_should_find_it_finished_in_time_once_the_shell_said
    refute ending_after("", "0\n").over
  end

  def test_should_give_no_code_when_the_shell_ended_without_saying_one
    assert_nil ending_after("", "").code
  end

  def test_should_say_it_ran_over_when_the_deadline_passed_first
    assert ending_over.over
  end

  def test_should_give_no_code_when_the_deadline_passed_first
    assert_nil ending_over.code
  end

  def test_should_kill_the_group_and_what_left_it_when_the_deadline_passed_first
    ending_over

    assert_equal [[:overran, SHELL]], @group_ends.calls
  end

  private

  # The fetch printed, its shell said, and both pipes closed.
  def ending_after(printed, said)
    [[@pipes.prints, printed], [@pipes.says, said]].each { |io, text| io.write(text) && io.close }
    ending(RUNNER::BUDGET)
  end

  # The fetch's output closed, its shell silent, the deadline passed.
  def ending_over
    @pipes.prints.close
    ending(NEVER)
  end

  def ending(timer)
    launch = RUNNER::Launch.new(group_end: @group_ends, drain: 5)
    started = RUNNER::Started.new(leader: Leader.new(pid: SHELL), reader: @pipes.printed)
    begun = FunCi::Trunk::Fetch::Begun.new(started: started, status: @pipes.status)
    FunCi::Trunk::FetchEnding.new(launch, timer).call(begun, 5)
  end
end
