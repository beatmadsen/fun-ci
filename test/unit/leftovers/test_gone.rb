# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/leftovers/gone"

# When a path fun-ci kept is gone (architecture.md, State and its lifetimes):
# missing, and not on a disk that may only be unmounted for now.
class TestGone < Minitest::Test
  MISSING = ->(_path) { false }
  PRESENT = ->(_path) { true }

  def test_should_call_a_missing_path_gone
    assert FunCi::Leftovers::Gone.path?("/Users/someone/code/app/.git", exist: MISSING)
  end

  def test_should_not_call_a_path_that_exists_gone
    refute FunCi::Leftovers::Gone.path?("/Users/someone/code/app/.git", exist: PRESENT)
  end

  def test_should_not_call_a_missing_path_on_a_macos_volume_gone
    refute FunCi::Leftovers::Gone.path?("/Volumes/Backup/app/.git", exist: MISSING)
  end

  def test_should_not_call_a_missing_path_under_media_gone
    refute FunCi::Leftovers::Gone.path?("/media/usb/app/.git", exist: MISSING)
  end

  def test_should_not_call_a_missing_path_under_run_media_gone
    refute FunCi::Leftovers::Gone.path?("/run/media/someone/usb/app/.git", exist: MISSING)
  end

  def test_should_not_call_a_missing_path_under_mnt_gone
    refute FunCi::Leftovers::Gone.path?("/mnt/disk/app/.git", exist: MISSING)
  end

  def test_should_call_a_missing_path_gone_when_a_mount_root_only_begins_its_first_folder_s_name
    assert FunCi::Leftovers::Gone.path?("/mntx/app/.git", exist: MISSING)
  end

  def test_should_ask_whether_the_path_itself_exists
    asked = []
    FunCi::Leftovers::Gone.path?("/Users/someone/code/app/.git", exist: ->(path) { asked << path })

    assert_equal ["/Users/someone/code/app/.git"], asked
  end
end
