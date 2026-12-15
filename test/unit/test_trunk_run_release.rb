# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/trunk_run_kit"

# The run's fetch of the trunk is reaped, freeing its id, only once the run
# names its group no more, however the check went.
class TestTrunkRunRelease < Minitest::Test
  include TrunkRunKit

  def test_should_forget_the_fetch_s_group_before_its_process_is_reaped
    recorder = TrunkRecorder.new
    trunk = FetchingTrunk.new(recorder.calls)
    FunCi::Pipeline::TrunkRun.start(trunk, "abc1234", recorder).finish(recorder)

    assert_equal [[:forgotten], [:released, "abc1234"]], recorder.calls.last(2)
  end

  def test_should_leave_unreaped_a_fetch_whose_group_the_run_still_names
    recorder = TrunkRecorder.new
    def recorder.forget_trunk_fetch = nil
    trunk = FetchingTrunk.new
    FunCi::Pipeline::TrunkRun.start(trunk, "abc1234", recorder).finish(recorder)

    assert_equal [[:finished, "abc1234"]], trunk.events
  end

  # Recording that the check began fails after the fetch has started.
  def test_should_wait_for_a_fetch_whose_check_could_not_be_recorded_before_it_is_reaped
    recorder = TrunkRecorder.new
    def recorder.trunk_check_started = raise(SQLite3::BusyException, "locked")
    trunk = FetchingTrunk.new
    FunCi::Pipeline::TrunkRun.start(trunk, "abc1234", recorder).finish(recorder)

    assert_equal [[:finished, "abc1234"], [:released, "abc1234"]], trunk.events
  end
end
