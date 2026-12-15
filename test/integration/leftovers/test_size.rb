# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/leftovers/size"

# A tree's size as `du` gives it: the blocks on disk, a file with several names
# counted once (acceptance-tests.md, AT-14.4).
class TestSize < Minitest::Test
  def setup = @dir = Dir.mktmpdir("size")
  def teardown = FileUtils.rm_rf(@dir)

  def test_should_count_a_file_with_two_hard_links_once
    File.write(File.join(@dir, "artefact"), "x" * 20_000)
    File.link(File.join(@dir, "artefact"), File.join(@dir, "again"))

    assert_equal blocks(@dir) + blocks(File.join(@dir, "artefact")), FunCi::Leftovers::Size.of(@dir)
  end

  def test_should_count_a_hard_link_made_in_another_folder_once
    File.write(File.join(@dir, "artefact"), "x" * 20_000)
    FileUtils.mkdir(File.join(@dir, "deps"))
    File.link(File.join(@dir, "artefact"), File.join(@dir, "deps", "artefact"))

    assert_equal [blocks(@dir), blocks(File.join(@dir, "deps")), blocks(File.join(@dir, "artefact"))].sum,
                 FunCi::Leftovers::Size.of(@dir)
  end

  def test_should_count_two_files_of_one_size_twice
    File.write(File.join(@dir, "one"), "x" * 20_000)
    File.write(File.join(@dir, "two"), "x" * 20_000)

    assert_equal blocks(@dir) + blocks(File.join(@dir, "one")) + blocks(File.join(@dir, "two")),
                 FunCi::Leftovers::Size.of(@dir)
  end

  def test_should_count_a_hard_linked_file_again_in_each_call
    File.write(File.join(@dir, "artefact"), "x" * 20_000)
    File.link(File.join(@dir, "artefact"), File.join(@dir, "again"))
    sizes = [File.join(@dir, "artefact"), File.join(@dir, "again")].map { |path| FunCi::Leftovers::Size.of(path) }

    assert_equal [blocks(File.join(@dir, "artefact"))] * 2, sizes
  end

  private

  def blocks(path) = File.lstat(path).blocks * 512
end
