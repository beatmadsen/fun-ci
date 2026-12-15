# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/leftovers/legacy_place"

# Whether `<git common dir>/fun-ci` is the folder fun-ci before 2.4 kept
# (acceptance-tests.md, AT-14.14): a folder, not a link, with no `.git` at its
# top, and readable.
class TestLegacyPlace < Minitest::Test
  # A disk of paths, each a folder, a file, a link, or an error lstat raises;
  # any other path is missing.
  class FakeDisk
    Entry = Data.define(:directory?)

    def initialize(paths)
      @paths = paths
    end

    def lstat(path)
      found = @paths.fetch(path) { raise Errno::ENOENT, path }
      raise found, path if found.is_a?(Class)

      Entry.new(directory?: found == :folder)
    end
  end

  REPOSITORY = "/code/app/.git"
  PLACE = "/code/app/.git/fun-ci"

  def test_should_take_a_folder_without_a_git_at_its_top_for_fun_ci_s
    assert fun_ci_s?(PLACE => :folder)
  end

  def test_should_not_take_a_checkout_for_fun_ci_s
    refute fun_ci_s?(PLACE => :folder, "#{PLACE}/.git" => :file)
  end

  def test_should_not_take_a_checkout_whose_git_is_a_folder_for_fun_ci_s
    refute fun_ci_s?(PLACE => :folder, "#{PLACE}/.git" => :folder)
  end

  def test_should_not_take_a_link_for_fun_ci_s
    refute fun_ci_s?(PLACE => :link)
  end

  def test_should_not_take_a_missing_folder_for_fun_ci_s
    refute fun_ci_s?({})
  end

  def test_should_not_take_a_folder_it_can_t_look_into_for_fun_ci_s
    refute fun_ci_s?(PLACE => :folder, "#{PLACE}/.git" => Errno::EACCES)
  end

  def test_should_not_take_a_place_it_can_t_read_for_fun_ci_s
    refute fun_ci_s?(PLACE => Errno::EACCES)
  end

  private

  def fun_ci_s?(paths) = FunCi::Leftovers::LegacyPlace.fun_ci_s?(REPOSITORY, disk: FakeDisk.new(paths))
end
