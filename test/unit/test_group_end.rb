# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/pipeline/group_end"

# What is killed of a command's process group as it ends (AT-14.8), with the
# kill and the process table stood in for. That a real member dies, and a
# real session's process stays, is in test_process_runner_leftovers.rb.
class TestGroupEnd < Minitest::Test
  STAGE = 300

  Row = FunCi::Evidence::ProcessTable::Row

  # The stage's group, and a child of its leader in a session of its own.
  ROWS = [Row.new(pid: STAGE, ppid: 1, pgid: STAGE, seconds: 1, command: "sh"),
          Row.new(pid: 320, ppid: STAGE, pgid: 320, seconds: 1, command: "daemon")].freeze

  def setup = @kills = []

  def test_should_kill_the_rest_of_the_group_but_not_what_left_it_after_a_normal_end
    group_end.finished(STAGE)

    assert_equal [[STAGE, []]], @kills
  end

  def test_should_kill_the_group_and_what_left_it_after_an_overrun
    group_end.overran(STAGE)

    assert_equal [[STAGE, [-320]]], @kills
  end

  private

  def group_end
    FunCi::Pipeline::GroupEnd.new(kill: ->(pid, escaped) { @kills << [pid, escaped] }, table: -> { ROWS })
  end
end
