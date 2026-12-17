# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/process_deadline"
require_relative "../../support/lifeline"
require_relative "../../support/fifo"
require_relative "../../support/forking_shell"
require "tmpdir"
require "fun_ci/evidence/command_runner"

# A project's extractor command, run for real (architecture.md, "Evidence of a failed stage").
class TestEvidenceCommandRunner < Minitest::Test
  include ProcessDeadline

  # A drain a runner that waited it out would still be in when the deadline fails the test.
  PAST_THE_DEADLINE = SECONDS * 10

  def setup = @dir = Dir.mktmpdir
  def teardown = FileUtils.remove_entry(@dir)

  def test_should_give_the_command_its_stdin_and_keep_its_stdout
    assert_equal "context\n", ran("cat").stdout
  end

  def test_should_run_the_command_in_the_worktree
    assert_equal "#{File.realpath(@dir)}\n", ran("pwd -P").stdout
  end

  def test_should_keep_the_command_s_exit_status
    assert_equal 3, ran("exit 3").exit_status
  end

  def test_should_keep_what_the_command_printed_to_stderr
    assert_equal "oops\n", ran("echo oops >&2").stderr
  end

  def test_should_kill_a_command_the_budget_runs_out_on
    assert_equal :budget, ran("exec sleep 30", seconds: 0.05).killed
  end

  # Once the drain is over (AT-14.8).
  def test_should_end_a_child_left_in_the_command_s_group
    Lifeline.open(@dir) do |lifeline|
      ran("#{lifeline.hold}; sleep 300 >/dev/null 2>&1 &")

      assert(within_deadline { lifeline.all_ended? })
    end
  end

  # Its budget runs out once it says it forks (ForkingShell).
  def test_should_end_every_child_of_a_command_forking_as_its_budget_runs_out
    Lifeline.open(@dir) do |lifeline|
      forking_until_out_of_time(lifeline)

      assert(within_deadline { lifeline.all_ended? })
    end
  end

  # What a process it started in a session of its own prints after the
  # command has ended, once it has left (a line on the FIFO); the rest of its
  # group is killed as it ends (AT-14.8).
  def test_should_keep_what_a_child_in_a_session_of_its_own_prints_within_the_drain
    left = fifo
    late = "ruby -e 'Process.setsid; File.write(ARGV[0], %(left\\n)); sleep 0.2; puts :late' #{left}"

    assert_equal "early\nlate\n", ran("#{late} & read _ < #{left}; echo early", drain: SECONDS).stdout
  end

  def test_should_not_wait_out_the_drain_once_everything_the_command_started_has_ended
    assert_equal "done\n", ran("echo done", drain: PAST_THE_DEADLINE).stdout
  end

  def test_should_kill_a_command_that_prints_more_than_its_limit
    assert_equal :overflow, ran("yes", limit: 1000).killed
  end

  # A child that leaves the process group keeps stdout open and can't be
  # killed with it; once it has left (a line on the FIFO), the command ends,
  # and the runner stops reading once the drain is over, so the child can't
  # hold the evidence up: the run is back while the child lives on.
  def test_should_not_wait_on_a_child_that_escaped_its_process_group
    left = fifo
    ran("#{escape(left)} & read _ < #{left}")

    assert_equal 1, Process.kill(0, File.read(escaped).to_i)
  ensure
    Process.kill("KILL", File.read(escaped).to_i) if File.exist?(escaped)
  end

  private

  # Runs a command that holds `lifeline` and forks, its budget running out once it says it forks.
  def forking_until_out_of_time(lifeline)
    Fifo.open(File.join(@dir, "forking")) do |forking|
      ran("#{lifeline.hold}; #{ForkingShell.bursts("echo > #{forking.path}")}", timer: ->(*) { forking.line && nil })
    end
  end

  # A FIFO a child writes a line to once it has left the command's group.
  def fifo = File.join(@dir, "left").tap { |path| File.mkfifo(path) }

  # A child that starts a session of its own, records its pid in `escaped`,
  # says so on `left`, and sleeps until the test kills it, holding the
  # command's stdout.
  def escape(left)
    "ruby -e 'Process.setsid; File.write(%(escaped.pid), Process.pid.to_s); " \
      "File.write(ARGV[0], %(left\\n)); sleep' #{left}"
  end

  def escaped = File.join(@dir, "escaped.pid")

  # The budget is no test's subject but the one that sets its own, so it
  # lasts as long as the deadline: on a starved machine a child Ruby took
  # over 10 s to start.
  def ran(command, seconds: SECONDS, **)
    within_deadline { runner(**).call(command, stdin: "context\n", seconds: seconds) }
  end

  def runner(limit: 262_144, drain: 0.2, timer: FunCi::Evidence::CommandRunner::BUDGET)
    limits = FunCi::Evidence::CommandRunner::Limits.new(bytes: limit, drain: drain)
    FunCi::Evidence::CommandRunner.new(dir: @dir, scratch: @dir, limits: limits, timer: timer)
  end
end
