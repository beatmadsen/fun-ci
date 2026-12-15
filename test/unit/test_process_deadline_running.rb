# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/process_deadline"

# The processes a wait that ran out names as still running: the test process's
# children and their groups, read from ps rows, each row's text as the
# table makes it from what ps prints, its columns padded as ps pads them.
class TestProcessDeadlineRunning < Minitest::Test
  TEST_PID = 100
  # As captured from ps on macOS.
  LISTING_PS = [9343, TEST_PID, 90,
                "9343 R          00:01 ps -A -o pid= -o ppid= -o pgid= -o stat= -o etime= -o command="].freeze
  STAGE = [71_212, TEST_PID, 71_212, "71212 SN         00:07 tail -f /dev/null"].freeze

  def test_should_leave_out_the_ps_that_lists_the_rows
    assert_empty ProcessDeadline.running([LISTING_PS], TEST_PID)
  end

  def test_should_name_a_child_still_running
    assert_equal [STAGE.last], ProcessDeadline.running([STAGE], TEST_PID)
  end
end
