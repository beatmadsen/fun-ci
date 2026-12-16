# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/probe_suite"

# Code under test that sends KILL to the process its test runs in, or to that
# process's group, ends the run with no test named: the mutation lane's worker
# dies and its mutant gets no verdict, and a parallel run waits for ever on
# the worker that died. The kill is refused and the test fails. The probes
# run as the mutation lane's workers do, each test in the suite's own process,
# so a probe without the guard ends at once; the one that kills its group is
# alone in it.
class TestSelfSignalGuard < Minitest::Test
  SERIAL = { "MUTATION_TESTING" => "1" }.freeze
  REFUSED = /TestProbe#test_probe sent KILL to the process it runs in/
  KILLS_A_CHILD = 'pipe = IO.pipe; pid = fork { pipe.last.close; pipe.first.read }; Process.kill("KILL", pid); ' \
                  "assert_equal 9, Process.wait2(pid).last.termsig"

  def test_should_fail_a_test_that_kills_its_own_process
    assert_match REFUSED, probe_output('Process.kill("KILL", Process.pid)')
  end

  def test_should_fail_a_test_that_kills_its_own_process_group
    assert_match REFUSED, probe_output('Process.kill("KILL", 0)', preamble: "Process.setpgrp")
  end

  def test_should_let_a_test_kill_a_process_it_started
    assert_match(/1 runs, 1 assertions, 0 failures, 0 errors/, probe_output(KILLS_A_CHILD))
  end

  private

  def probe_output(body, preamble: "") = ProbeSuite.capture(body, preamble: preamble, env: SERIAL).first
end
