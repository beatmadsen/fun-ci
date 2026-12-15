# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/baseline_report"

class TestBaselineReport < Minitest::Test
  STUCK = "still waiting on a process after 5 s; running: 4242 S 00:05 tail -f /dev/null"

  def setup = @out = StringIO.new

  def test_a_failing_unmutated_run_writes_each_failure_with_its_message
    report_run(unarmed, passing("test_prints", 0.1), failing("test_drains", 5.0))

    assert_includes @out.string, "TestStage#test_drains [test/stage.rb:7]: #{STUCK}"
  end

  def test_a_failing_unmutated_run_writes_the_seconds_of_every_test_it_ran
    report_run(unarmed, passing("test_prints", 0.25), failing("test_drains", 5.0))

    assert_includes @out.string, "0.250 s pass TestStage#test_prints"
  end

  def test_a_passing_unmutated_run_writes_nothing
    report_run(unarmed, passing("test_prints", 0.1))

    assert_empty @out.string
  end

  def test_a_mutants_run_writes_nothing_of_the_failure_that_kills_it
    report_run(BaselineReport.new(@out, armed: -> { true }), failing("test_drains", 0.1))

    assert_empty @out.string
  end

  def test_its_plugin_is_a_module_minitest_takes_as_a_plugin
    assert_kind_of Module, BaselineReport.plugin(@out, armed: -> { false })
  end

  def test_its_plugin_adds_a_report_to_the_reporter_of_the_run_starting
    run_reporter = Minitest.reporter = Minitest::CompositeReporter.new
    BaselineReport.plugin(@out, armed: -> { false }).minitest_plugin_init({})

    assert_kind_of BaselineReport, run_reporter.reporters.last
  ensure
    Minitest.reporter = nil
  end

  private

  def unarmed = BaselineReport.new(@out, armed: -> { false })

  def report_run(reporter, *results)
    results.each { |result| reporter.record(result) }
    reporter.report
  end

  def passing(name, seconds) = result(name, seconds, [])

  def failing(name, seconds) = result(name, seconds, [stuck])

  def stuck = Minitest::Assertion.new(STUCK).tap { |failure| failure.set_backtrace(["test/stage.rb:7"]) }

  def result(name, seconds, failures)
    Minitest::Result.new(name).tap do |result|
      result.klass = "TestStage"
      result.time = seconds
      result.failures = failures
    end
  end
end
