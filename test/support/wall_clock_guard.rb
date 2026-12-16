# frozen_string_literal: true

require_relative "spawn_guard"

# Only tests under test/integration/process let the code under test read the
# monotonic clock. A budget measured against it, as the evidence budget is,
# runs out on a starved machine, and the test then fails for the machine's
# reason. A read from lib/ during any other test raises and fails it, naming
# the test, which hands the code a clock of its own instead.
module WallClockGuard
  class Forbidden < SecurityError; end

  LIB = "#{File.expand_path("../../lib", __dir__)}/".freeze

  module Hook
    def clock_gettime(...)
      WallClockGuard.check(caller_locations(1, 1).first.path)
      super
    end
  end

  def self.install = Process.singleton_class.prepend(Hook)

  def self.check(reader)
    return unless SpawnGuard.fast? && reader.start_with?(LIB)

    raise Forbidden, "#{SpawnGuard.test} read the wall clock in #{reader.delete_prefix(LIB)}; hand it a clock, " \
                     "or the test must live in test/integration/process"
  end
end
