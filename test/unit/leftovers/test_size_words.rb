# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/leftovers/size"

# A leftover's size in the words `du -h` uses for it (acceptance-tests.md,
# AT-14.4). Each expected value is what macOS's `du -A -h` printed for a file
# of that many bytes.
class TestSizeWords < Minitest::Test
  def test_should_write_under_a_thousand_bytes_as_bytes
    assert_equal "512B", words(512)
  end

  def test_should_write_under_ten_units_with_one_decimal
    assert_equal "4.0K", words(4096)
  end

  def test_should_write_under_a_thousand_units_as_whole_ones
    assert_equal "999K", words(1_022_976)
  end

  def test_should_go_to_the_next_unit_from_nine_hundred_ninety_nine_and_a_half
    assert_equal "1.0M", words(1_023_488)
  end

  def test_should_go_to_the_next_unit_from_a_thousand
    assert_equal "1.0M", words(1_024_000)
  end

  def test_should_keep_one_decimal_up_to_nine_point_nine_five
    assert_equal "9.9M", words(10_432_512)
  end

  def test_should_round_to_a_whole_ten_from_nine_point_nine_five
    assert_equal "10M", words(10_433_536)
  end

  def test_should_write_gigabytes
    assert_equal "1.1G", words(1_153_433_600)
  end

  private

  def words(bytes) = FunCi::Leftovers::Size.words(bytes)
end
