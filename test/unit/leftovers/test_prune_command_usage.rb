# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/leftovers/prune_command"
require "fun_ci/pipeline/trigger_params"
require "stringio"

# `fun-ci prune` given options it doesn't take runs nothing and says so.
class TestPruneCommandUsage < Minitest::Test
  def test_should_exit_with_a_usage_error
    assert_equal 64, prune("--leftovers")
  end

  def test_should_say_which_options_go_together
    prune("--leftovers")

    assert_equal "fun-ci prune: takes --leftovers and --dry-run together, or neither\n", @io.stderr.string
  end

  private

  def prune(*args)
    @io = FunCi::Pipeline::Io.new(stdout: StringIO.new, stderr: StringIO.new)
    FunCi::Leftovers::PruneCommand.new(io: @io, state_dir: "/nowhere", project_dir: "/nowhere").run(args)
  end
end
