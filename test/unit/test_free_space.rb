# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/persistence/free_space"

# A database file is worth shrinking once a quarter of its pages are free
# (acceptance-tests.md, AT-14.18).
class TestFreeSpace < Minitest::Test
  def test_should_be_worth_returning_when_exactly_a_quarter_of_the_pages_are_free
    assert space(free: 25, total: 100).worth_returning?
  end

  def test_should_not_be_worth_returning_when_less_than_a_quarter_is_free
    refute space(free: 24, total: 100).worth_returning?
  end

  def test_should_count_the_free_pages_in_bytes
    assert_equal 12_288, space(free: 3, total: 100).bytes
  end

  private

  def space(free:, total:) = FunCi::Persistence::FreeSpace.new(free: free, total: total, page_size: 4096)
end
