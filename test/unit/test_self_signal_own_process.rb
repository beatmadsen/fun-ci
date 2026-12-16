# frozen_string_literal: true

require_relative "../test_helper"

# Which kills end the process a test runs in (test/support/self_signal_guard.rb).
class TestSelfSignalOwnProcess < Minitest::Test
  OWN = SelfSignalGuard::OwnProcess.new(pid: 500, group: 400)
  # The process group of a sender that is not in the test's.
  ELSEWHERE = 900

  def test_should_be_killed_by_a_kill_of_its_pid
    assert OWN.killed_by?("KILL", 500, ELSEWHERE)
  end

  def test_should_not_be_killed_by_a_kill_of_another_pid
    refute OWN.killed_by?("KILL", 501, ELSEWHERE)
  end

  def test_should_be_killed_by_a_kill_of_its_group
    assert OWN.killed_by?("KILL", -400, ELSEWHERE)
  end

  def test_should_not_be_killed_by_a_kill_of_the_group_numbered_as_its_pid
    refute OWN.killed_by?("KILL", -500, ELSEWHERE)
  end

  def test_should_be_killed_by_a_kill_of_the_senders_group_when_the_sender_is_in_its_group
    assert OWN.killed_by?("KILL", 0, 400)
  end

  def test_should_not_be_killed_by_a_kill_of_the_senders_group_when_the_sender_left_its_group
    refute OWN.killed_by?("KILL", 0, ELSEWHERE)
  end

  def test_should_be_killed_by_a_kill_of_its_group_given_as_a_negative_signal
    assert OWN.killed_by?("-KILL", 400, ELSEWHERE)
  end

  def test_should_not_be_killed_by_a_negative_signal_to_the_group_numbered_as_its_pid
    refute OWN.killed_by?("-KILL", 500, ELSEWHERE)
  end

  def test_should_know_kill_in_each_spelling_ruby_takes
    assert_equal [true, true, true, true],
                 [OWN.killed_by?(:KILL, 500, ELSEWHERE), OWN.killed_by?("SIGKILL", 500, ELSEWHERE),
                  OWN.killed_by?(9, 500, ELSEWHERE), OWN.killed_by?(-9, 400, ELSEWHERE)]
  end

  def test_should_not_be_killed_by_a_signal_it_can_catch
    refute OWN.killed_by?("TERM", 500, ELSEWHERE)
  end

  def test_should_not_be_killed_by_the_check_that_it_exists
    refute OWN.killed_by?(0, 500, ELSEWHERE)
  end
end
