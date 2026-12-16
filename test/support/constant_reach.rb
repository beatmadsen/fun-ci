# frozen_string_literal: true

require_relative "constant_names"
require_relative "require_graph"

# Each place a Ruby file names a constant that lib/ defines in a file the
# named file's requires don't reach (RequireGraph#closure), as "path:line
# names X, defined in Y". The mutation lane loads all of lib/ before any test,
# so there a test can run lib code its requires never load; with none of
# these, a test runs only lib files its requires reach. A class or module
# opened in several files is defined in each. Files are read by path from the
# repository's root (`files[path]`), so a Hash stands in for the tree.
class ConstantReach
  def self.over(files, lib_paths)
    pairs = lib_paths.flat_map { |path| ConstantNames.of(files[path]).defined.map { |name| [name, path] } }
    new(files, pairs.group_by(&:first).transform_values { |found| found.map(&:last).uniq })
  end

  # +definers+: the files that define each constant of lib/, by full name.
  def initialize(files, definers)
    @files = files
    @graph = RequireGraph.new(files)
    @definers = definers
  end

  def offences(path)
    reached = @graph.closure(path)
    ConstantNames.of(@files[path]).named.filter_map { |named| offence(path, named, reached) }
  end

  private

  def offence(path, named, reached)
    name = named.candidates.find { |candidate| @definers.key?(candidate) }
    unreached = name ? @definers[name] - reached : []
    "#{path}:#{named.line} names #{name}, defined in #{unreached.join(", ")}" unless unreached.empty?
  end
end
