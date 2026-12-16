# frozen_string_literal: true

require_relative "require_graph"

# A walk from one test file through every file it requires inside the
# repository, followed through, test_helper.rb apart since every test requires
# it. It reaches lib/ when a file on the way names a FunCi constant or is a
# file under lib/: only then can the test run lib code in its own process.
# It follows only a require or require_relative of a literal string
# (RequireGraph), and names every other require-like line on the way, which
# it cannot follow.
class RequireWalk
  HELPER = "test/test_helper.rb"
  NAMES_FUN_CI = /\bFunCi\b/

  def initialize(files, start)
    @files = files
    @graph = RequireGraph.new(files)
    @start = start
  end

  def reaches_lib? = reached.any? { |path| lib?(path) || @files[path].match?(NAMES_FUN_CI) }

  # Each as "path: line".
  def unreadable_requires = reached.reject { |path| lib?(path) }.flat_map { |path| @graph.unreadable_lines(path) }

  private

  def reached = @graph.reach([HELPER], [@start]) { |path| lib?(path) ? [] : @graph.requires(path) } - [HELPER]

  def lib?(path) = path.start_with?("lib/")
end
