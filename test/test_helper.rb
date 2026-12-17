# frozen_string_literal: true

require "minitest/autorun"
require_relative "support/common_libraries"
CommonLibraries.require_each

require_relative "support/guard_installation"
require_relative "support/fake_recorder"
require_relative "support/fake_status"
require_relative "support/fun_ci_test_project"
require_relative "support/database_test_setup"
require_relative "support/pipeline_test_helpers"

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)
GuardInstallation.install

# Mutineer already forks a worker per mutant; forking again here would multiply
# processes until the machine runs out of memory, so a mutation run is serial.
# Otherwise a run forks a worker per core, or as many as PARALLEL_WORKERS says.
unless ENV["MUTATION_TESTING"]
  Minitest.parallel_executor = ActiveSupport::Testing::ParallelizeExecutor.new(
    size: Integer(ENV.fetch("PARALLEL_WORKERS", Concurrent.processor_count)),
    with: :processes,
    threshold: 0
  )
end
