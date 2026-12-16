# frozen_string_literal: true

# Which files of the repository each Ruby file requires, read from its text:
# a require or require_relative of a literal string, resolved as Ruby would
# with lib/ and test/ on the load path, to a file of the repository. Files
# are read by path from the repository's root (`files[path]`), nil when there
# is none, so a Hash stands in for the tree. Read from the text, without
# Prism, since the Rakefile loads this on Ruby 3.2.
class RequireGraph
  LOAD_PATH = %w[lib test].freeze
  REQUIRE = /^\s*(require|require_relative)[\s(]+["']([^"']+)["']/
  REQUIRE_LIKE = /^\s*(Kernel\.)?(require|require_relative|load|autoload)\b/

  def initialize(files)
    @files = files
    @requires = {}
  end

  # The files +start+ loads through every require on the way, lib's own
  # among them, +start+ included.
  def closure(start) = reach([], [start]) { |path| requires(path) }

  # Grows +seen+ by +paths+ and every file +follow+ names from one of them.
  def reach(seen, paths, &)
    return seen if paths.empty?

    fresh = paths.uniq - seen
    reach(seen + fresh, fresh.flat_map(&), &)
  end

  def requires(path)
    @requires[path] ||= @files[path].scan(REQUIRE).filter_map { |kind, name| resolve(path, kind, name) }
  end

  # The require-like lines of +path+ that name no file by a literal string,
  # each as "path: line".
  def unreadable_lines(path)
    lines = @files[path].lines.grep(REQUIRE_LIKE).grep_v(REQUIRE)
    lines.map { |line| "#{path}: #{line.strip}" }
  end

  private

  def resolve(path, kind, name)
    file = "#{name.delete_suffix(".rb")}.rb"
    candidates(path, kind, file).find { |candidate| @files[candidate] }
  end

  def candidates(path, kind, name)
    return [File.expand_path(name, "/#{File.dirname(path)}").delete_prefix("/")] if kind == "require_relative"

    LOAD_PATH.map { |dir| File.join(dir, name) }
  end
end
