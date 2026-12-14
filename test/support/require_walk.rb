# frozen_string_literal: true

# A walk from one test file through every file it requires inside the
# repository, followed through, test_helper.rb apart since every test requires
# it. It reaches lib/ when a file on the way names a FunCi constant or is a
# file under lib/: only then can the test run lib code in its own process.
# It follows only a require or require_relative of a literal string, and
# names every other require-like line on the way, which it cannot follow.
# Files are read by path from the repository's root (`files[path]`), nil when
# there is none, so a Hash stands in for the tree. Read from the text, without
# Prism, since the Rakefile loads this on Ruby 3.2.
class RequireWalk
  HELPER = "test/test_helper.rb"
  LOAD_PATH = %w[lib test].freeze
  REQUIRE = /^\s*(require|require_relative)[\s(]+["']([^"']+)["']/
  REQUIRE_LIKE = /^\s*(Kernel\.)?(require|require_relative|load|autoload)\b/
  NAMES_FUN_CI = /\bFunCi\b/

  def initialize(files, start)
    @files = files
    @start = start
  end

  def reaches_lib? = reached.any? { |path| lib?(path) || @files[path].match?(NAMES_FUN_CI) }

  # Each as "path: line".
  def unreadable_requires = reached.reject { |path| lib?(path) }.flat_map { |path| unreadable_lines(path) }

  private

  def reached = grow([HELPER], [@start]) - [HELPER]

  def grow(seen, paths)
    return seen if paths.empty?

    fresh = paths.uniq - seen
    grow(seen + fresh, fresh.flat_map { |path| lib?(path) ? [] : requires(path) })
  end

  def lib?(path) = path.start_with?("lib/")

  def unreadable_lines(path)
    lines = @files[path].lines.grep(REQUIRE_LIKE).grep_v(REQUIRE)
    lines.map { |line| "#{path}: #{line.strip}" }
  end

  def requires(path)
    @files[path].scan(REQUIRE).filter_map { |kind, name| resolve(path, kind, name) }
  end

  def resolve(path, kind, name)
    file = "#{name.delete_suffix(".rb")}.rb"
    candidates(path, kind, file).find { |candidate| @files[candidate] }
  end

  def candidates(path, kind, name)
    return [File.expand_path(name, "/#{File.dirname(path)}").delete_prefix("/")] if kind == "require_relative"

    LOAD_PATH.map { |dir| File.join(dir, name) }
  end
end
