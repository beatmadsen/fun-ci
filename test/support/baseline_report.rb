# frozen_string_literal: true

require "minitest"

# The mutation lane's runs of the unmutated tests (mutineer's coverage capture
# and its clean checks) keep no output of their own: mutineer points a test
# child's stdout at /dev/null, and StrayStderrGuard's file of its stderr is
# never read, since the child ends with exit!. A red baseline was named by
# file alone. When such a run fails, this writes every test it ran with its
# seconds, then each failure with its message, to `out`, the lane's own
# stderr (test/mutation_boot.rb). A mutant's run, which mutineer arms to stop
# at its first failure, fails as a kill, and nothing is written for it.
class BaselineReport < Minitest::AbstractReporter
  PREFIX = "[mutation baseline]"

  def self.install(out, armed:) = Minitest.register_plugin(plugin(out, armed: armed))

  # Minitest takes a module whose minitest_plugin_init adds to each run's reporter as the run starts.
  def self.plugin(out, armed:)
    Module.new.tap do |plugin|
      plugin.define_singleton_method(:minitest_plugin_init) do |_options|
        Minitest.reporter << BaselineReport.new(out, armed: armed)
      end
    end
  end

  def initialize(out, armed:)
    super()
    @out = out
    @armed = armed
    @results = []
  end

  def record(result) = @results << result

  def report
    failed = @results.reject(&:passed?)
    return if failed.empty? || @armed.call

    @out.puts(*@results.map { |result| timing(result) }, *failed.map { |result| failure(result) })
    @out.flush
  end

  private

  def timing(result) = format("#{PREFIX} %.3f s %s %s#%s", result.time, verdict(result), result.klass, result.name)

  def verdict(result) = result.passed? ? "pass" : "FAIL"

  def failure(result) = "#{PREFIX} #{result.location}: #{result.failure.message}"
end
