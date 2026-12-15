# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/trunk/fetch"

# How a fetch went, from how its shell ended (architecture.md, Checking against the trunk).
class TestFetched < Minitest::Test
  ENDED = FunCi::Trunk::FetchEnding::Ended

  def test_should_find_nothing_wrong_with_a_fetch_whose_git_exited_with_no_error
    assert_nil fetched(ENDED.new(output: "", code: 0, over: false)).error
  end

  def test_should_give_git_s_reason_when_it_exited_otherwise
    assert_equal "fatal: no remote", fetched(ENDED.new(output: "fatal: no remote\n", code: 128, over: false)).error
  end

  def test_should_say_the_fetch_was_stopped_when_its_shell_said_no_code
    assert_equal "git fetch was stopped before it finished",
                 fetched(ENDED.new(output: "fatal: no remote\n", code: nil, over: false)).error
  end

  def test_should_say_no_answer_came_within_the_deadline_when_it_ran_over
    assert_equal "no answer within 20 s", fetched(ENDED.new(output: "", code: nil, over: true)).error
  end

  def test_should_read_the_exit_code_a_status_line_gives
    assert_equal 128, FunCi::Trunk::FetchEnding.code("128\n")
  end

  def test_should_read_no_exit_code_from_a_line_that_is_no_number
    assert_nil FunCi::Trunk::FetchEnding.code("12 3\n")
  end

  def test_should_read_no_exit_code_when_no_line_came
    assert_nil FunCi::Trunk::FetchEnding.code(nil)
  end

  private

  def fetched(ended) = FunCi::Trunk::Fetch.fetched(ended, 20)
end
