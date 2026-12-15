# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/leftovers/folder_inventory"
require "fun_ci/pipeline/worktrees"

# A project folder's last use, read from the disk as it is.
class TestFolderInventory < Minitest::Test
  CHANGED = Time.at(1_700_000_123)

  def setup
    @state = Dir.mktmpdir("state")
    @folder = File.join(@state, "projects", FunCi::Pipeline::Worktrees.folder_name("/code/app/.git"))
  end

  def teardown = FileUtils.rm_rf(@state)

  def test_should_know_no_last_use_for_a_folder_that_is_gone
    assert_nil FunCi::Leftovers::FolderInventory.new(@folder).last_use
  end

  def test_should_take_an_empty_folder_s_own_change_for_its_last_use
    FileUtils.mkdir_p(@folder)
    File.utime(CHANGED, CHANGED, @folder)

    assert_equal CHANGED, FunCi::Leftovers::FolderInventory.new(@folder).last_use
  end
end
