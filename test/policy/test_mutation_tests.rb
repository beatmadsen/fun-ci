# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/project_rakefile"

# Mutineer captures each test file it is handed, alone, before any mutant, and
# picks a mutant's tests by the lines they ran. So the mutation lane hands it
# only the test files that can run lib code (MutationScope.tests), drawn from
# every test file of the test lane, which still runs them all.
class TestMutationTests < Minitest::Test
  def test_should_hand_mutineer_or_leave_out_every_test_file_of_the_test_lane
    every = ProjectRakefile.test_files("test") - ["test/test_helper.rb"]

    assert_equal every.sort, (mutation_tests + MutationScope.tests_left_out(every)).sort
  end

  def test_should_hand_mutineer_a_test_of_lib_code
    assert_includes mutation_tests, "test/unit/test_stage_runner.rb"
  end

  def test_should_leave_out_a_test_of_the_test_harness_s_guards
    refute_includes mutation_tests, "test/integration/process/test_spawn_guard.rb"
  end

  # A require the walk can't read could reach lib code, and leave the test out
  # of the lane with nothing to show it: mutineer reports a mutant no test
  # covers as no-coverage, outside the score.
  def test_should_read_every_require_on_the_way_from_a_left_out_test
    assert_empty MutationScope.unreadable_requires(ProjectRakefile.test_files("test") - ["test/test_helper.rb"])
  end
end
