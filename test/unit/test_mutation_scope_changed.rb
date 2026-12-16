# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/mutation_scope"

# Which test files `rake mutation:changed` hands mutineer: those whose
# requires reach a lib file that changed, on a made-up tree of path to text.
# A test that can't load a file can't run its lines (the constants it names
# are in files its requires reach: test_requires_reach_named_constants.rb).
class TestMutationScopeChanged < Minitest::Test
  TREE = {
    "test/test_helper.rb" => "",
    "test/unit/test_a.rb" => "require_relative \"../test_helper\"\nrequire_relative \"../support/kit\"\n",
    "test/support/kit.rb" => "require \"fun_ci/a\"\n",
    "lib/fun_ci/a.rb" => "require_relative \"b\"\n",
    "lib/fun_ci/b.rb" => "",
    "test/unit/test_c.rb" => "require_relative \"../test_helper\"\nrequire \"fun_ci/c\"\n",
    "lib/fun_ci/c.rb" => ""
  }.freeze

  def test_should_keep_a_test_whose_requires_reach_a_changed_file_through_a_support_file_and_lib
    assert_equal ["test/unit/test_a.rb"], kept(["lib/fun_ci/b.rb"])
  end

  def test_should_leave_out_a_test_whose_requires_reach_no_changed_file
    assert_equal ["test/unit/test_c.rb"], kept(["lib/fun_ci/c.rb"])
  end

  def test_should_keep_a_test_a_changed_file_reaches_through_the_test_helper
    tree = TREE.merge("test/test_helper.rb" => "require \"fun_ci/c\"\n")

    assert_equal %w[test/unit/test_a.rb test/unit/test_c.rb],
                 MutationScope.tests_reaching(%w[test/unit/test_a.rb test/unit/test_c.rb], ["lib/fun_ci/c.rb"],
                                              RequireGraph.new(tree))
  end

  private

  def kept(changed)
    MutationScope.tests_reaching(%w[test/unit/test_a.rb test/unit/test_c.rb], changed, RequireGraph.new(TREE))
  end
end
