# frozen_string_literal: true

require_relative "database_test_setup"
require "fun_ci/persistence/pipeline_run"
require "fun_ci/persistence/stage_job"

# Finished pipeline runs and their stages, written into DatabaseTestSetup's @db.
module PipelineTestHelpers
  include DatabaseTestSetup

  def create_completed_run(commit, branch)
    run_id = create_pipeline_run(commit, branch, "completed")
    %w[lint build fast slow].each { |stage| create_stage_job(run_id, stage, "running", "completed") }
    run_id
  end

  def create_failed_run(commit, branch)
    run_id = create_pipeline_run(commit, branch, "failed")
    create_stage_job(run_id, "lint", "running", "completed")
    create_stage_job(run_id, "build", "running", "completed")
    create_stage_job(run_id, "fast", "running", "failed")
    create_stage_job(run_id, "slow")
    run_id
  end

  def create_pipeline_run(commit, branch, final_status)
    run_id = FunCi::Persistence::PipelineRun.create(@db, commit_hash: commit, branch: branch)
    FunCi::Persistence::PipelineRun.update_status(@db, run_id, "running")
    FunCi::Persistence::PipelineRun.update_status(@db, run_id, final_status)
    run_id
  end

  def create_stage_job(run_id, stage, *statuses)
    job_id = FunCi::Persistence::StageJob.create(@db, pipeline_run_id: run_id, stage: stage)
    statuses.each { |status| FunCi::Persistence::StageJob.update_status(@db, job_id, status) }
    job_id
  end
end
