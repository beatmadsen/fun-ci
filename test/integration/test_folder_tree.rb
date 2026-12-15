# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/pipeline/folder_tree"
require "fileutils"
require "tmpdir"

# A folder fun-ci removes even where a tool left part of it read-only, as Go
# leaves its module cache, without changing anything outside it.
class TestFolderTree < Minitest::Test
  def setup
    @dir = Dir.mktmpdir
    @tree = File.join(@dir, "slot-1")
  end

  def teardown
    FileUtils.chmod_R("u+rwx", @dir)
    FileUtils.remove_entry(@dir)
  end

  def test_should_remove_a_folder_that_holds_a_read_only_folder_with_a_file_in_it
    read_only_folder_in_tree

    FunCi::Pipeline::FolderTree.new(@tree).remove

    refute File.exist?(@tree)
  end

  def test_should_keep_the_entry_named_when_it_removes_all_but_it
    FileUtils.mkdir_p(File.join(@tree, ".git"))
    File.write(File.join(@tree, "built.o"), "")

    FunCi::Pipeline::FolderTree.new(@tree).remove_all_but(".git")

    assert_equal [".git"], Dir.children(@tree)
  end

  def test_should_leave_a_read_only_folder_it_links_to_read_only_when_it_is_removed
    outside = read_only_folder_linked_from_tree

    FunCi::Pipeline::FolderTree.new(@tree).remove

    assert_equal "500", format("%o", File.stat(outside).mode & 0o777)
  end

  private

  def read_only_folder_in_tree
    cache = File.join(@tree, "go", "pkg", "mod")
    FileUtils.mkdir_p(cache)
    File.write(File.join(cache, "module.go"), "")
    File.chmod(0o500, cache)
  end

  def read_only_folder_linked_from_tree
    outside = File.join(@dir, "outside")
    FileUtils.mkdir_p([outside, @tree])
    File.symlink(outside, File.join(@tree, "link"))
    File.chmod(0o500, outside)
    outside
  end
end
