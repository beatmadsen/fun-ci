# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/constant_reach"
require_relative "../support/dynamic_loads"
require_relative "../support/mutation_scope"
require_relative "../support/project_rakefile"

# The mutation lane loads all of lib/ before any test, so there a test could
# run lib code its requires never load. A walk over a test's requires finds
# every lib file it can run only while every lib constant a file names is in
# a file its requires reach, and every file a test loads is named by a
# literal the walk can follow.
class TestRequiresReachNamedConstants < Minitest::Test
  ROOT = MutationScope::ROOT
  RUBY = "{lib,test,script,contract,renderer/tools}/**/*.rb"

  def test_should_require_the_file_of_every_lib_constant_a_file_names
    reach = ConstantReach.over(MutationScope.method(:text), MutationScope.sources)

    offences = Dir.glob(RUBY, base: ROOT).sort.flat_map { |path| reach.offences(path) }

    assert_empty offences
  end

  def test_should_load_by_a_literal_every_file_a_test_loads
    graph = RequireGraph.new(MutationScope.method(:text))
    loaded = ProjectRakefile.test_files("test").flat_map { |test| graph.closure(test) }.uniq

    assert_empty(loaded.flat_map { |path| DynamicLoads.new(MutationScope.text(path), path).lines })
  end
end
