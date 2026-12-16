# frozen_string_literal: true

require "prism"

# The constants a Ruby source defines, by full name (a class, a module, or an
# assignment), and those it names, each with the full names it can mean,
# innermost scope first, as Ruby looks a constant up lexically.
class ConstantNames < Prism::Visitor
  Named = Data.define(:candidates, :line)

  def self.of(source)
    names = new
    Prism.parse(source).value.accept(names)
    names
  end

  attr_reader :defined, :named

  def initialize
    super
    @scopes = [[]]
    @defined = []
    @named = []
  end

  def visit_class_node(node) = enter(node) { node.superclass&.accept(self) }

  def visit_module_node(node) = enter(node) { nil }

  def visit_constant_write_node(node)
    @defined << (@scopes.last + [node.name.to_s]).join("::")
    super
  end

  def visit_constant_path_write_node(node)
    parts = path(node.target)
    @defined << (@scopes.last + parts).join("::") if parts
    node.value.accept(self)
  end

  def visit_constant_read_node(node) = name([node.name.to_s], node)

  def visit_constant_path_node(node)
    parts = path(node)
    parts ? name(parts, node) : super
  end

  private

  def enter(node)
    scope = @scopes.last + (path(node.constant_path) || [])
    @defined << scope.join("::")
    yield
    within(scope) { node.body&.accept(self) }
  end

  def within(scope)
    @scopes.push(scope)
    yield
    @scopes.pop
  end

  def name(parts, node)
    candidates = @scopes.reverse.map { |scope| (scope + parts).join("::") }
    @named << Named.new(candidates.uniq, node.location.start_line)
  end

  # A constant's path as written (`A::B`), nil when it starts at anything but
  # a constant (`self.class::B`); `::B` as B.
  def path(node)
    case node
    when Prism::ConstantReadNode then [node.name.to_s]
    when Prism::ConstantPathNode then parent_path(node)
    end
  end

  def parent_path(node)
    return [node.name.to_s] unless node.parent

    parent = path(node.parent)
    parent && (parent + [node.name.to_s])
  end
end
