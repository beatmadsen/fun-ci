# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/evidence/command_runner"

# What a project's extractor command is kept as once it has ended: its stdout
# cut to the limit, why it was killed, and its output as UTF-8
# (architecture.md, "Evidence of a failed stage"). That a real command is
# killed and read: test_evidence_command_runner.rb.
class TestCommandRan < Minitest::Test
  LIMIT = 10

  def test_should_keep_stdout_up_to_its_limit
    assert_equal "x" * LIMIT, ran(stdout: "x" * (LIMIT + 1)).stdout
  end

  def test_should_say_a_command_that_printed_past_its_limit_was_killed_for_it
    assert_equal :overflow, ran(stdout: "x" * (LIMIT + 1)).killed
  end

  def test_should_not_say_a_command_that_printed_exactly_its_limit_was_killed
    assert_nil ran(stdout: "x" * LIMIT).killed
  end

  def test_should_say_a_command_the_budget_ran_out_on_was_killed_for_that_whatever_it_printed
    assert_equal :budget, ran(stdout: "x" * (LIMIT + 1), out_of_time: true).killed
  end

  def test_should_keep_the_command_s_exit_status
    assert_equal 3, ran(stdout: "").exit_status
  end

  def test_should_mark_stdout_that_is_not_valid_unicode
    assert_equal "ok?", ran(stdout: "ok\xFF".b).stdout
  end

  def test_should_mark_stderr_that_is_not_valid_unicode
    assert_equal "oops?", ran(stdout: "", stderr: "oops\xFF".b).stderr
  end

  private

  def ran(stdout:, stderr: "".b, out_of_time: false)
    ended = FunCi::Evidence::CommandEnd::Ended.new(status: FakeStatus.new(false, 3, nil), stdout: stdout.b,
                                                   out_of_time: out_of_time)
    FunCi::Evidence::CommandRunner::Ran.of(ended, stderr, LIMIT)
  end
end
