# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/pipeline/turn_queue"
require "fun_ci/pipeline/slot_lock"

# A slow suite entering its branch's queue while a remover takes the queue's
# folder away (architecture.md, the lock-file protocol).
class TestTurnQueueFolder < Minitest::Test
  TICKET = FunCi::Pipeline::TurnTicket.new(place: 3, id: 8)

  def setup
    @dir = Dir.mktmpdir
    @queue_dir = File.join(@dir, "0123456789abcdef")
  end

  def teardown = FileUtils.remove_entry(@dir)

  def test_should_hold_its_ticket_when_the_folder_vanished_after_it_was_made
    queue = FunCi::Pipeline::TurnQueue.new(@queue_dir, make_dir: vanishing_once)
    held = queue.holding(TICKET) { FunCi::Pipeline::SlotLock.held?(File.join(@queue_dir, TICKET.name)) }

    assert held
  end

  # The bound on trying again, which stops a retry without end.
  def test_should_give_up_when_the_folder_vanishes_at_every_entry
    queue = FunCi::Pipeline::TurnQueue.new(@queue_dir, make_dir: ->(dir) { FileUtils.rm_rf(dir) })

    assert_raises(FunCi::Pipeline::LockFile::Unsteady) { queue.holding(TICKET) { nil } }
  end

  private

  # Makes the folder; the first time a remover takes it away at once.
  def vanishing_once
    removals = [->(dir) { FileUtils.rm_rf(dir) }]
    lambda do |dir|
      FileUtils.mkdir_p(dir)
      (removals.shift || ->(_dir) {}).call(dir)
    end
  end
end
