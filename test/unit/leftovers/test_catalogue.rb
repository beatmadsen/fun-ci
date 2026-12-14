# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/leftovers/catalogue"

# The catalogue walks the kinds of leftover in its order, and a path one kind
# lists is not listed again by a later one (architecture.md, State and its
# lifetimes).
class TestLeftoverCatalogue < Minitest::Test
  MACHINE = FunCi::Leftovers::Machine.new(state_dir: "/state", db: nil, now: Time.at(0))

  # A kind that lists one leftover at a path, giving its own name as the reason.
  class FixedKind
    def initialize(path, reason)
      @path = path
      @reason = reason
    end

    def new(_machine) = self
    def leftovers = [FunCi::Leftovers::Leftover.new(kind: self, path: @path, reason: @reason, bytes: 0)]
  end

  def test_should_list_each_kind_s_leftovers_in_the_catalogue_s_order
    kinds = [FixedKind.new("/state/b", "first"), FixedKind.new("/state/a", "second")]

    assert_equal %w[first second], leftovers(kinds).map(&:reason)
  end

  def test_should_list_a_path_once_as_the_first_kind_found_it
    kinds = [FixedKind.new("/state/a", "first"), FixedKind.new("/state/a", "second")]

    assert_equal %w[first], leftovers(kinds).map(&:reason)
  end

  private

  def leftovers(kinds) = FunCi::Leftovers::Catalogue.leftovers(MACHINE, kinds: kinds)
end
