# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/probe_suite"
require "tmpdir"

# A test outside test/integration/process fails when the code it runs reads the
# monotonic clock, as a budget measured against it does: on a starved machine
# such a budget runs out, and the test fails for the machine's reason. The
# probe suite names its own directory through FUN_CI_NO_SPAWN_DIRS and a
# process/ directory inside it through FUN_CI_SPAWN_DIRS.
class TestWallClockGuard < Minitest::Test
  BUDGETED = 'require "fun_ci/evidence/collector"'
  READ = "FunCi::Evidence::Collector::MONOTONIC.call"

  def test_should_fail_a_fast_lane_test_whose_code_reads_the_clock
    assert_match(%r{TestProbe#test_probe read the wall clock in fun_ci/evidence/collector\.rb}, probe_output(READ))
  end

  def test_should_let_a_fast_lane_test_read_the_clock_itself
    assert_match(/1 runs, .* 0 failures, 0 errors/, probe_output("Process.clock_gettime(Process::CLOCK_MONOTONIC)"))
  end

  def test_should_let_a_test_in_a_process_directory_run_code_that_reads_the_clock
    assert_match(/1 runs, .* 0 failures, 0 errors/, probe_output(READ, subdir: "process"))
  end

  private

  def probe_output(body, subdir: ".")
    Dir.mktmpdir("wall-clock-guard") do |dir|
      probe_dir = File.join(dir, subdir).tap { |path| FileUtils.mkdir_p(path) }
      ProbeSuite.capture(body, dir: probe_dir, preamble: BUDGETED, env: lanes(File.realpath(dir))).first
    end
  end

  def lanes(root) = { "FUN_CI_NO_SPAWN_DIRS" => root, "FUN_CI_SPAWN_DIRS" => File.join(root, "process") }
end
