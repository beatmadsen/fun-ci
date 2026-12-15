# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/leftovers/gone"

# When a path fun-ci kept is gone (architecture.md, State and its lifetimes):
# stat says it is missing, it is under no mount root, and the nearest folder
# that exists has entries, so no disk that is away could hold it. Whatever
# can't be read is never gone.
class TestGone < Minitest::Test
  # A disk of paths, each a folder with entries, an empty folder, a file, a
  # dangling link, a folder that can't be listed, or an error that stat and
  # lstat raise; any other path is missing.
  class FakeDisk
    Entry = Data.define(:directory?)

    def initialize(paths)
      @paths = { "/" => :folder }.merge(paths)
    end

    def stat(path)
      return lstat(path) unless @paths[path] == :link

      raise Errno::ENOENT, path
    end

    def lstat(path)
      found = @paths.fetch(path) { raise Errno::ENOENT, path }
      raise found, path if found.is_a?(Class)

      Entry.new(directory?: %i[folder empty unlistable].include?(found))
    end

    def empty?(path)
      raise Errno::EACCES, path if @paths[path] == :unlistable

      @paths[path] == :empty
    end
  end

  CHECKOUT = "/Users/someone/code/app/.git"
  HOME = { "/Users" => :folder, "/Users/someone" => :folder }.freeze

  def test_should_call_a_missing_path_under_a_folder_with_entries_gone
    assert gone?(CHECKOUT, HOME)
  end

  def test_should_not_call_a_path_that_exists_gone
    refute gone?(CHECKOUT, HOME.merge("/Users/someone/code" => :folder, "/Users/someone/code/app" => :folder,
                                      CHECKOUT => :folder))
  end

  def test_should_not_call_a_path_whose_stat_is_refused_gone
    refute gone?(CHECKOUT, HOME.merge(CHECKOUT => Errno::EACCES))
  end

  def test_should_not_call_a_path_whose_stat_fails_on_a_stale_handle_gone
    refute gone?(CHECKOUT, HOME.merge(CHECKOUT => Errno::ESTALE))
  end

  def test_should_not_call_a_path_through_a_file_gone
    refute gone?(CHECKOUT, HOME.merge(CHECKOUT => Errno::ENOTDIR))
  end

  # A mount point whose disk is away.
  def test_should_not_call_a_missing_path_under_an_empty_folder_gone
    refute gone?(CHECKOUT, HOME.merge("/Users/someone/code" => :empty))
  end

  def test_should_not_call_a_missing_path_under_a_dangling_link_gone
    refute gone?(CHECKOUT, HOME.merge("/Users/someone/code" => :link))
  end

  def test_should_not_call_a_dangling_link_gone
    refute gone?(CHECKOUT, HOME.merge("/Users/someone/code" => :folder, "/Users/someone/code/app" => :folder,
                                      CHECKOUT => :link))
  end

  def test_should_not_call_a_missing_path_under_a_file_gone
    refute gone?(CHECKOUT, HOME.merge("/Users/someone/code" => :file))
  end

  def test_should_not_call_a_missing_path_under_a_folder_that_can_t_be_listed_gone
    refute gone?(CHECKOUT, HOME.merge("/Users/someone/code" => :unlistable))
  end

  def test_should_not_call_a_missing_path_under_a_folder_lstat_fails_on_gone
    refute gone?(CHECKOUT, HOME.merge("/Users/someone/code" => Errno::EIO))
  end

  def test_should_not_call_a_path_gone_when_nothing_above_it_exists
    refute gone?(CHECKOUT, "/" => Errno::ENOENT)
  end

  def test_should_not_call_a_missing_path_on_a_macos_volume_gone
    refute gone?("/Volumes/Backup/app/.git", "/Volumes" => :folder)
  end

  def test_should_not_call_a_missing_path_under_media_gone
    refute gone?("/media/usb/app/.git", "/media" => :folder)
  end

  def test_should_not_call_a_missing_path_under_run_media_gone
    refute gone?("/run/media/someone/usb/app/.git", "/run" => :folder, "/run/media" => :folder)
  end

  def test_should_not_call_a_missing_path_under_mnt_gone
    refute gone?("/mnt/disk/app/.git", "/mnt" => :folder)
  end

  def test_should_call_a_missing_path_gone_when_a_mount_root_only_begins_its_first_folder_s_name
    assert gone?("/mntx/app/.git", "/mntx" => :folder)
  end

  private

  def gone?(path, paths) = FunCi::Leftovers::Gone.path?(path, disk: FakeDisk.new(paths))
end
