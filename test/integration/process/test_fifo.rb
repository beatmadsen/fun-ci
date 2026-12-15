# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/fifo"
require_relative "../../support/process_deadline"

# A FIFO a process writes a line to, for a test to wait on. On macOS a
# reader waiting for a FIFO's end of file can miss it, so the wait ends at
# the line and never needs the end. The writer here is the test itself.
class TestFifo < Minitest::Test
  include ProcessDeadline

  def setup
    @dir = Dir.mktmpdir
    @fifo = Fifo.make(File.join(@dir, "said"))
  end

  def teardown
    @fifo.close
    FileUtils.remove_entry(@dir)
  end

  def test_a_writer_opens_it_without_waiting_for_the_test_to_read
    File.open(@fifo.path, File::WRONLY | File::NONBLOCK, &:close)
  end

  def test_one_opened_for_a_block_is_closed_after_it
    opened = Fifo.open(File.join(@dir, "for-a-block")) { |fifo| fifo }

    assert_raises(IOError) { within_deadline { opened.line } }
  end

  def test_the_wait_ends_at_the_line_while_its_writer_still_holds_it_open
    File.open(@fifo.path, File::WRONLY | File::NONBLOCK) do |writer|
      writer.syswrite("held\n")

      assert_equal("held\n", within_deadline { @fifo.line })
    end
  end
end
