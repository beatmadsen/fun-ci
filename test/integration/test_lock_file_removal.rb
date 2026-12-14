# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/pipeline/lock_file"
require "tmpdir"

# Removing a lock file only while holding it, and only the file its path
# still names (architecture.md, the lock-file protocol). Two descriptors of
# one process flock apart, as two processes do.
class TestLockFileRemoval < Minitest::Test
  LOCK_FILE = FunCi::Pipeline::LockFile

  def setup
    @dir = Dir.mktmpdir
    @path = File.join(@dir, "turns", "slot-0.lock")
    @open = []
  end

  def teardown
    @open.each(&:close)
    FileUtils.remove_entry(@dir)
  end

  def test_should_not_remove_a_lock_file_someone_holds
    keep(LOCK_FILE.take_if_free(@path))
    LOCK_FILE.remove_if_free(@path) { nil }

    assert_path_exists @path
  end

  def test_should_remove_a_lock_file_nobody_holds
    keep(LOCK_FILE.take_if_free(@path)).close
    LOCK_FILE.remove_if_free(@path) { nil }

    refute_path_exists @path
  end

  def test_should_tell_the_remover_it_removed_the_file
    keep(LOCK_FILE.take_if_free(@path)).close

    assert_equal(true, LOCK_FILE.remove_if_free(@path) { nil })
  end

  def test_should_tell_the_remover_it_removed_nothing_while_the_file_is_held
    keep(LOCK_FILE.take_if_free(@path))

    assert_equal(false, LOCK_FILE.remove_if_free(@path) { nil })
  end

  def test_should_tell_the_remover_it_removed_nothing_when_the_file_is_missing
    assert_equal(false, LOCK_FILE.remove_if_free(@path) { nil })
  end

  def test_should_remove_the_file_only_after_the_guarded_thing
    keep(LOCK_FILE.take_if_free(@path)).close
    there_while_guarded = nil
    LOCK_FILE.remove_if_free(@path) { there_while_guarded = File.exist?(@path) }

    assert there_while_guarded
  end

  # Another remover took the file away after this one opened it, and a taker made it again.
  def test_should_remove_nothing_when_the_path_stopped_naming_the_file_it_opened
    LOCK_FILE.remove_if_free(@path, open: opened_before_another_removal) { nil }

    assert_path_exists @path
  end

  def test_should_tell_the_remover_it_removed_nothing_when_the_path_stopped_naming_the_file_it_opened
    assert_equal(false, LOCK_FILE.remove_if_free(@path, open: opened_before_another_removal) { nil })
  end

  private

  def keep(file) = file.tap { @open << file }

  # An open of the file at the path, made before another remover removed it
  # and a taker made and took the path's file again.
  def opened_before_another_removal
    keep(LOCK_FILE.take_if_free(@path)).close
    opened = keep(File.new(@path, File::RDONLY))
    LOCK_FILE.remove_if_free(@path) { nil }
    keep(LOCK_FILE.take_if_free(@path))
    ->(_path) { opened }
  end
end
