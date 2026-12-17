# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/process_deadline"
require_relative "../../support/lifeline"
require_relative "../../support/fifo"
require "fun_ci/persistence/database"
require "fun_ci/persistence/pipeline_recorder"
require "fun_ci/persistence/active_runs"
require "fun_ci/pipeline/run_canceller"

# A stage whose shell is forking as the cancel's KILL arrives (AT-1.6): on
# macOS the child born in that fork misses the signal, and with the run's
# processes dead nothing else ends it, so the canceller kills the group
# again while a member lives. Measured: one KILL left a member alive in 30
# of 40 groups forking as this one does on macOS, and in none of 40 on Linux.
class TestRunCancellerForkingStage < Minitest::Test
  include DatabaseTestSetup
  include ProcessDeadline

  # Forks in bursts, each killed and reaped before the next, so the shell is
  # forking most of the time and never holds more than twenty children.
  BURSTS = "while :; do for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do sleep 300 & done; " \
           "kill $(jobs -p) 2>/dev/null; wait; done"

  def setup
    setup_test_db
    @lifeline = Lifeline.new(@dir)
    @recorder = FunCi::Persistence::DbRecorder.new(@db)
    @run_id = @recorder.create_run(commit_hash: "abc1234", branch: "main", project_path: "/project")
  end

  def teardown
    @lifeline.close
    teardown_test_db
  end

  def test_should_stop_a_child_born_as_the_kill_reached_its_stage
    stage = forking_stage
    FunCi::Persistence::ActiveRuns.with_id(@db, @run_id).each { |run| FunCi::Pipeline::RunCanceller.new.cancel(@db, run) }
    within_deadline { Process.wait(stage) }

    assert(within_deadline { @lifeline.all_ended? })
  end

  private

  # The run's stage, recorded as a pipeline records it, once it is forking.
  def forking_stage
    Fifo.open(File.join(@dir, "forking")) do |forking|
      pid = start_forking(forking.path)
      @recorder.stage_process(@recorder.start_stage("fast"), pid)
      within_deadline { forking.line }
      pid
    end
  end

  # In a process group of its own, as ProcessRunner starts a stage; it says on `said` that it forks.
  def start_forking(said)
    Process.spawn("sh", "-c", "#{@lifeline.hold}; echo > #{said}; #{BURSTS}", pgroup: true, %i[out err] => File::NULL)
  end
end
