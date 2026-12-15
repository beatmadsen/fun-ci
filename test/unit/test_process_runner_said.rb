# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/pipeline/process_runner"

# The pipe a command's shell text names is handed at descriptor 8, one digit
# as dash needs, beside the held files from 10 up; a command without one is
# handed nothing at 8.
class TestProcessRunnerSaid < Minitest::Test
  RUNNER = FunCi::Pipeline::ProcessRunner
  FileStandIn = Data.define(:fileno)

  def test_should_hand_the_pipe_the_shell_names_at_descriptor_eight
    said = FileStandIn.new(fileno: 12)

    assert_equal({ 8 => said }, RUNNER.descriptors(RUNNER::Launch.new(said: said)))
  end

  def test_should_hand_the_held_files_beside_it_from_descriptor_ten
    lock = FileStandIn.new(fileno: 8)

    assert_equal [10, 8], RUNNER.descriptors(RUNNER::Launch.new(held: [lock], said: FileStandIn.new(fileno: 9))).keys
  end

  def test_should_hand_nothing_at_descriptor_eight_without_a_pipe_to_say_on
    assert_equal [10], RUNNER.descriptors(RUNNER::Launch.new(held: [FileStandIn.new(fileno: 8)])).keys
  end
end
