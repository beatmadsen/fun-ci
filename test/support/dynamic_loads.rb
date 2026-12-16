# frozen_string_literal: true

require "prism"

# The calls in a Ruby source that load a file it names by anything but a
# string literal (`require File.join(root, "x")`, `load path`), each as
# "path:line": a walk over requires (RequireGraph) can't follow them. Text
# that only reads like such a call, in a string or a heredoc, is not one.
class DynamicLoads
  LOADS = %i[require require_relative load autoload].freeze

  def initialize(source, path)
    @root = Prism.parse(source).value
    @path = path
  end

  def lines = calls(@root).map { |node| "#{@path}:#{node.location.start_line}" }

  private

  def calls(node)
    own = dynamic_load?(node) ? [node] : []
    own + node.compact_child_nodes.flat_map { |child| calls(child) }
  end

  def dynamic_load?(node)
    return false unless node.is_a?(Prism::CallNode) && LOADS.include?(node.name) && kernel?(node.receiver)

    !node.arguments&.arguments&.last.is_a?(Prism::StringNode)
  end

  def kernel?(receiver) = receiver.nil? || (receiver.is_a?(Prism::ConstantReadNode) && receiver.name == :Kernel)
end
