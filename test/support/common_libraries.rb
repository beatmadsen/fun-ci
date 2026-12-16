# frozen_string_literal: true

# The libraries every test file loads through test_helper.rb, besides
# Minitest's autorun, which only a test run itself wants. The mutation lane's
# boot loads them once, before it forks a process for each test file and
# each mutant (test/mutation_boot.rb).
module CommonLibraries
  def self.require_each
    require "minitest"
    require "active_support"
    require "active_support/testing/parallelization"
    require "active_support/testing/parallelize_executor"
    require "concurrent/utility/processor_counter"
  end
end
