# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../../script/glibc_floor"

# The newest glibc a Linux renderer may ask for (docs/architecture.md,
# Distribution), read from `objdump -T`. The fixture is GNU objdump 2.42's
# reading of the x86_64-linux renderer in the 2.5.0 platform gem, built on
# Ubuntu 22.04.
class TestGlibcFloor < Minitest::Test
  RENDERER = File.read(File.expand_path("../fixtures/glibc/renderer-2.5.0-x86_64-objdump.txt", __dir__))

  def test_should_pass_a_renderer_that_needs_no_newer_glibc_than_the_floor
    assert_predicate GlibcFloor.check(RENDERER, "2.34"), :passed
  end

  def test_should_fail_a_renderer_that_needs_a_newer_glibc_than_the_floor
    refute_predicate GlibcFloor.check(RENDERER, "2.33"), :passed
  end

  def test_should_name_the_symbols_that_need_a_newer_glibc_than_the_floor
    dump = "0 DF *UND* 0 (GLIBC_2.35) pidfd_open\n0 DF *UND* 0 (GLIBC_2.34) dlsym\n"

    assert_equal "needs glibc 2.35, above the floor 2.34: pidfd_open (GLIBC_2.35)", GlibcFloor.check(dump, "2.34").line
  end

  def test_should_say_the_newest_glibc_a_passing_renderer_needs
    assert_equal "needs glibc 2.34 at most, within the floor 2.34", GlibcFloor.check(RENDERER, "2.34").line
  end

  def test_should_compare_versions_by_number_not_by_text
    dump = "0 DF *UND* 0 (GLIBC_2.9) a\n0 DF *UND* 0 (GLIBC_2.10) b\n"

    refute_predicate GlibcFloor.check(dump, "2.9"), :passed
  end

  def test_should_read_versions_objdump_prints_without_parentheses
    dump = "0 DF *UND* 0 GLIBC_2.17 memcpy\n"

    assert_predicate GlibcFloor.check(dump, "2.34"), :passed
  end

  def test_should_fail_a_binary_that_names_no_glibc_version
    dump = "0 DF *UND* 0 (GLIBC_PRIVATE) _dl_x\n0 DF *UND* 0 (GCC_3.0) _Unwind_Resume\n"

    refute_predicate GlibcFloor.check(dump, "2.34"), :passed
  end
end
