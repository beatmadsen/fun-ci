# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/pipeline/turn_queue"

# Removing a branch's queue folder while slow suites come and go
# (architecture.md, Removing a lock file never leaves two holders): the free
# tickets go one by one under the lock-file protocol, then the folder, only
# once it is empty.
class TestTurnQueueRemoval < Minitest::Test
  TICKET = FunCi::Pipeline::TurnTicket.new(place: 3, id: 8)

  def setup
    @dir = Dir.mktmpdir
    @queue_dir = File.join(@dir, "0123456789abcdef")
    @queue = FunCi::Pipeline::TurnQueue.new(@queue_dir)
  end

  def teardown = FileUtils.remove_entry(@dir)

  def test_should_leave_a_waiting_suite_s_ticket_and_its_folder
    left = @queue.holding(TICKET) do
      @queue.remove_if_free
      File.exist?(File.join(@queue_dir, TICKET.name))
    end

    assert left
  end

  def test_should_remove_free_tickets_and_then_the_folder
    FileUtils.mkdir_p(@queue_dir)
    FileUtils.touch(File.join(@queue_dir, TICKET.name))
    FileUtils.touch(File.join(@queue_dir, "#{TICKET.name}.4711.new"))
    @queue.remove_if_free

    refute_path_exists @queue_dir
  end
end
