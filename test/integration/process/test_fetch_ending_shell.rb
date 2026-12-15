# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/process_deadline"
require "shellwords"
require "fun_ci/trunk/fetch"

# A real shell says its command's exit code on the status pipe as the fetch's
# does, and is left unreaped (Trunk::FetchEnding); test/unit/trunk/test_fetch_ending.rb
# has the rest of how a fetch ended.
class TestFetchEndingShell < Minitest::Test
  include ProcessDeadline

  PROCESS_RUNNER = FunCi::Pipeline::ProcessRunner
  SAYS = "#{PROCESS_RUNNER::SAID}>&-; echo $? >&#{PROCESS_RUNNER::SAID}".freeze

  # The shell each test left unreaped.
  def teardown = @begun.started.leader.reap

  def test_should_give_the_exit_code_of_a_command_that_succeeded
    assert_equal 0, ending("true #{SAYS}").code
  end

  def test_should_give_the_exit_code_of_a_command_that_failed
    assert_equal 3, ending("(exit 3) #{SAYS}").code
  end

  def test_should_give_no_code_when_the_shell_was_killed_before_saying_one
    assert_nil ending("kill -KILL $$").code
  end

  def test_should_leave_the_shell_unreaped
    ending("true #{SAYS}")

    assert zombie?(@begun.started.leader.pid)
  end

  private

  def ending(script)
    launch = PROCESS_RUNNER::Launch.new
    status, said = IO.pipe
    command = "sh -c #{Shellwords.escape(script)}"
    started = Object.new.extend(PROCESS_RUNNER).start_process(command, launch.with(said: said))
    said.close
    @begun = FunCi::Trunk::Fetch::Begun.new(started: started, status: status)
    within_deadline { FunCi::Trunk::FetchEnding.new(launch, PROCESS_RUNNER::BUDGET).call(@begun, 20) }
  end

  def zombie?(pid) = `ps -o stat= -p #{pid}`.start_with?("Z")
end
