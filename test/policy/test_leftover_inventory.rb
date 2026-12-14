# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/leftovers/catalogue"

# AT-14.3: every kind of leftover the catalogue walks is named in the
# inventory table of architecture.md, "State and its lifetimes".
class TestLeftoverInventory < Minitest::Test
  ARCHITECTURE = File.expand_path("../../docs/architecture.md", __dir__)

  def test_every_kind_the_catalogue_walks_is_named_in_the_inventory
    kinds = FunCi::Leftovers::Catalogue::KINDS.map { |kind| kind.name.delete_prefix("FunCi::Leftovers::") }

    assert_empty kinds - inventory.scan(/`(Kinds::\w+)`/).flatten
  end

  def test_the_inventory_is_found
    assert_match(/^\| Kind of state \|/, inventory)
  end

  private

  def inventory
    section = File.read(ARCHITECTURE)[/^## State and its lifetimes\n(.*?)(?=^## )/m, 1].to_s
    section.lines.grep(/^\|/).join
  end
end
