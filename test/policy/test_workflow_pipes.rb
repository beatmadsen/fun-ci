# frozen_string_literal: true

require_relative "../test_helper"
require "yaml"

# GitHub runs a step that names no shell with `bash -e`, where a pipeline ends
# as its last command does: a script that dies while piped into `tee` leaves
# the step green, and a job that reads the step's outputs finds none. A step
# that names bash runs with `-eo pipefail`, so every step that pipes names it.
class TestWorkflowPipes < Minitest::Test
  WORKFLOWS = Dir[File.expand_path("../../.github/workflows/*.yml", __dir__)].freeze
  PIPE = /(?<!\|)\|(?!\|)/

  def test_should_name_bash_on_every_step_that_pipes
    assert_empty(piped.reject { |step| step["shell"] == "bash" }.map { |step| step["run"] })
  end

  def test_should_find_the_step_that_pipes_the_mutation_lanes_into_its_outputs
    assert(piped.any? { |step| step["run"].include?("ruby script/mutation_lanes.rb") })
  end

  private

  def piped = WORKFLOWS.flat_map { |file| steps(file) }.select { |step| step["run"].to_s.match?(PIPE) }

  def steps(file) = YAML.safe_load_file(file).fetch("jobs").values.flat_map { |job| job.fetch("steps", []) }
end
