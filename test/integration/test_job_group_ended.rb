# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/job_checkout"
require "fun_ci/persistence/database"
require "fun_ci/persistence/job_runs"
require "fun_ci/persistence/job_recorder"
require "fun_ci/persistence/active_jobs"
require "fun_ci/pipeline/stage_end"
require "fun_ci/jobs/job"

# A failed job's script group has ended by the time its evidence is
# collected, so its id is no longer recorded then, as a stage's is not
# (test_stage_group_ended.rb).
class TestJobGroupEnded < Minitest::Test
  include DatabaseTestSetup

  SOAK = FunCi::Jobs::Job.new(name: "soak", cadence: "weekly", script: "/project/.fun-ci/weekly/soak.sh")
  FAILED = FunCi::Pipeline::StageEnd::Finished.new(output: "boom", status: FakeStatus.new(false, 1), timed_out: false)

  # Reads the job's recorded groups while the evidence is collected.
  class Collecting
    attr_reader :groups

    def initialize(db, id)
      @db = db
      @id = id
    end

    def collect(_output, _outcome)
      @groups = FunCi::Persistence::ActiveJobs.with_id(@db, @id).flat_map(&:stage_groups)
      FunCi::Evidence::Document.broken("collected")
    end

    def masked(output) = output
  end

  def setup
    setup_test_db
    runs = FunCi::Persistence::JobRuns.new(@db, JobCheckout.of("/project"))
    @id = runs.claim(SOAK, commit: { sha: "abc1234", branch: "main" }, lock_file: "/soak.lock", now: Time.now)
    @recorder = FunCi::Persistence::JobRecorder.new(@db)
    @recorder.started_by(@id, 100)
    @recorder.stage_process(@id, 200)
  end

  def teardown = teardown_test_db

  def test_should_list_no_group_of_a_failed_job_while_its_evidence_is_collected
    collecting = Collecting.new(@db, @id)
    FunCi::Pipeline::StageEnd.new(@recorder, @id, collecting).record(FAILED)

    assert_empty collecting.groups
  end
end
