# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/persistence/database"
require "fun_ci/persistence/pipeline_recorder"
require "fun_ci/persistence/active_runs"
require "fun_ci/pipeline/stage_end"
require "fun_ci/pipeline/run_canceller"

# A failed stage's process group has ended by the time its evidence is
# collected, which takes seconds; its id is no longer recorded then, so a
# cancel meanwhile signals nothing that may be another process's, and still
# records the stage cancelled.
class TestStageGroupEnded < Minitest::Test
  include DatabaseTestSetup

  GROUP = 4545
  FAILED = FunCi::Pipeline::StageEnd::Finished.new(output: "boom", status: FakeStatus.new(false, 1), timed_out: false)

  # Does what a test asks while the evidence is collected.
  class Collecting
    def initialize(&while_collecting) = @while_collecting = while_collecting

    def collect(_output, _outcome)
      @while_collecting.call
      FunCi::Evidence::Document.broken("collected")
    end

    def masked(output) = output
  end

  def setup
    setup_test_db
    @recorder = FunCi::Persistence::DbRecorder.new(@db)
    @run_id = @recorder.create_run(commit_hash: "abc1234", branch: "main")
    @recorder.slot_taken("/slot-0.lock")
    @job_id = @recorder.start_stage("fast")
    @recorder.stage_process(@job_id, GROUP)
  end

  def teardown = teardown_test_db

  def test_should_list_no_group_of_a_failed_stage_while_its_evidence_is_collected
    groups = nil
    record_failure { groups = FunCi::Persistence::ActiveRuns.groups(@db, @run_id) }

    assert_empty groups
  end

  def test_should_record_cancelled_a_stage_cancelled_while_its_evidence_is_collected
    status = nil
    record_failure do
      cancel
      status = FunCi::Persistence::StageJob.find(@db, @job_id)[:status]
    end

    assert_equal "cancelled", status
  end

  private

  def record_failure(&) = FunCi::Pipeline::StageEnd.new(@recorder, @job_id, Collecting.new(&)).record(FAILED)

  def cancel
    canceller = FunCi::Pipeline::RunCanceller.new(killer: ->(*) {}, slot_held: ->(_lock) { true },
                                                  process_table: -> { [] })
    FunCi::Persistence::ActiveRuns.with_id(@db, @run_id).each { |run| canceller.cancel(@db, run) }
  end
end
