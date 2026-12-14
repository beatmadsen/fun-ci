# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/pipeline/lock_file"
require "tmpdir"

# Taking and removing a lock file, so that a taker and a remover never leave
# two holders on two files of one path (architecture.md, the lock-file
# protocol). Two descriptors of one process flock apart, as two processes do.
class TestLockFile < Minitest::Test
  LOCK_FILE = FunCi::Pipeline::LockFile

  # Raised by a stand-in held lock asked to wait for it, a wait without end.
  class WouldWaitForever < StandardError; end

  # A lock file opened as a taker opens it, which raises when asked to wait
  # for its lock: with another holder, that wait would never end.
  class NoWaitingFile < File
    def flock(mode)
      raise WouldWaitForever if mode.nobits?(File::LOCK_NB)

      super
    end
  end

  def setup
    @dir = Dir.mktmpdir
    @path = File.join(@dir, "turns", "slot-0.lock")
    @open = []
  end

  def teardown
    @open.each(&:close)
    FileUtils.remove_entry(@dir)
  end

  # The taker opened the file, then a remover took it away before the taker's flock.
  def test_should_hold_the_file_its_path_names_when_a_removal_came_between_open_and_lock
    keep(LOCK_FILE.take_if_free(@path)).close
    opened_before = keep(File.new(@path, File::RDWR))
    LOCK_FILE.remove_if_free(@path) { nil }
    held = keep(LOCK_FILE.take(@path, open: first_then_real(->(_path) { opened_before })))

    assert_equal 1, held.stat.nlink, "the taker holds a file no path names"
  end

  def test_should_wait_for_a_held_lock_when_taking_it
    keep(LOCK_FILE.take_if_free(@path))

    assert_raises(WouldWaitForever) { LOCK_FILE.take(@path, open: method(:opened_without_waiting)) }
  end

  def test_should_answer_nil_for_a_held_lock_when_taking_it_only_if_free
    keep(LOCK_FILE.take_if_free(@path))

    assert_nil LOCK_FILE.take_if_free(@path)
  end

  # A remover took the folder away between the taker making it and opening the file.
  def test_should_make_the_folder_again_when_it_was_removed
    vanishing = lambda do |path|
      FileUtils.rm_rf(File.dirname(path))
      LOCK_FILE::OPEN.call(path)
    end
    held = keep(LOCK_FILE.take_if_free(@path, open: first_then_real(vanishing)))

    assert_equal File.stat(@path).ino, held.stat.ino
  end

  # The bound on trying again, which stops a retry without end.
  def test_should_give_up_when_the_path_stops_naming_the_file_at_every_take
    assert_raises(LOCK_FILE::Unsteady) { LOCK_FILE.take_if_free(@path, open: method(:opened_and_removed)) }
  end

  private

  def keep(file) = file.tap { @open << file }

  def opened_without_waiting(path) = keep(NoWaitingFile.new(path, File::RDWR | File::CREAT))

  # Opens as a taker does, then a remover unlinks the path at once.
  def opened_and_removed(path)
    file = keep(LOCK_FILE::OPEN.call(path))
    File.unlink(path)
    file
  end

  # Opens through `first` the first time, then as a taker does.
  def first_then_real(first)
    opens = [first]
    ->(path) { (opens.shift || LOCK_FILE::OPEN).call(path) }
  end
end
