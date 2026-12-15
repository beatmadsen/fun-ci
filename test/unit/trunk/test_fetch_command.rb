# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/trunk/fetch"

# The fetch's shell text names only one-digit descriptors in its
# redirections: dash, /bin/sh on Debian and Ubuntu, reads `10>&-` as an
# argument and refuses `>&10` (Bad fd number).
class TestFetchCommand < Minitest::Test
  REF = FunCi::Trunk::Ref.new(remote: "origin", branch: "main")

  def test_should_name_only_one_digit_descriptors_in_its_redirections
    assert_empty Shellwords.split(FunCi::Trunk::Fetch.command(REF)).last.scan(/\d{2,}>|>&\d{2,}/)
  end
end
