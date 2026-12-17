# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/probe_suite"
require_relative "../../support/process_deadline"
require_relative "../../support/lifeline"
require_relative "../../support/forking_shell"
require "tmpdir"

# A wait on a process that outlasts its deadline fails the test, naming what
# was still running, so a hang in a run nobody watched can be told from a
# slow machine afterwards. The mutation lane's short deadline keeps it quick.
class TestProcessDeadline < Minitest::Test
  include ProcessDeadline

  SERIAL = { "MUTATION_TESTING" => "1" }.freeze
  PREAMBLE = 'require "support/process_deadline"; Minitest::Test.include(ProcessDeadline)'
  HANG = <<~RUBY
    reader, writer = IO.pipe
    Process.spawn("sh", "-c", "exec sleep 3600", out: writer)
    writer.close
    within_deadline { reader.read }
  RUBY

  def setup
    @dir = Dir.mktmpdir
    @lifeline = Lifeline.new(@dir)
  end

  def teardown
    @lifeline.close
    FileUtils.remove_entry(@dir)
  end

  def test_should_name_the_process_still_running_when_a_wait_runs_out
    output, = ProbeSuite.capture(HANG, preamble: PREAMBLE, env: SERIAL)

    assert_match(/still waiting on a process after 5 s; running: \d+ .*sleep 3600/, output)
  end

  # A child's shell forking as the KILL arrives keeps the child born in that
  # fork (ForkingShell) unless its group is killed again.
  def test_should_stop_every_member_of_a_forking_child_s_group_when_a_wait_fails
    ProbeSuite.capture(failing_once_forking(@lifeline), preamble: PREAMBLE, env: SERIAL)

    assert(within_deadline { @lifeline.all_ended? })
  end

  private

  # A probe whose wait fails once its child, a shell holding `lifeline` in a group of its own, says it forks.
  def failing_once_forking(lifeline)
    script = "#{lifeline.hold}; #{ForkingShell.bursts("echo forking")}"
    <<~RUBY
      reader, writer = IO.pipe
      Process.spawn("sh", "-c", #{script.inspect}, pgroup: true, out: writer, err: File::NULL)
      writer.close
      within_deadline { reader.gets && raise("stopped") }
    RUBY
  end
end
