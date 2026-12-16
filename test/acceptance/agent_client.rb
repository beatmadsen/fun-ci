# frozen_string_literal: true

require "stringio"
require "fun_ci/agent/commands"
require "fun_ci/persistence/pipeline_run"
require "fun_ci/persistence/stage_job"
require "fun_ci/persistence/trunk_checks"
require "fun_ci/persistence/trunk_fetches"
require "fun_ci/jobs/checkout"
require_relative "trigger_workspace"
require_relative "../support/fake_git"
require_relative "../support/fake_clock"
require_relative "../support/fake_pipeline"
require_relative "../support/trunk_kit"
require_relative "../support/fake_trunk_now"
require_relative "../support/job_recording"

# Acceptance test client for the commands an agent runs in a project: tests
# record runs as the pipeline would and read what the agent sees.
class AgentClient
  include TrunkKit
  include JobRecording

  Fakes = Data.define(:git, :clock, :pipeline, :trunk)
  Outcome = Data.define(:stdout, :exit_code)

  def self.open = new(TriggerWorkspace.create)

  def initialize(workspace)
    @workspace = workspace
    @fakes = Fakes.new(git: FakeGit.new(workspace.project_dir), clock: FakeClock.new, pipeline: FakePipeline.new,
                       trunk: FakeTrunkNow.new)
  end

  def close = @workspace.close
  def db = @workspace.db
  def git = @fakes.git
  def clock = @fakes.clock
  def pipeline = @fakes.pipeline
  def trunk = @fakes.trunk
  def stdout = @outcome.stdout
  def exit_code = @outcome.exit_code

  def status(*args) = agent("status", args)
  def runs(*args) = agent("runs", args)
  def wait(*args) = agent("wait", args)
  def events(*args) = agent("events", args)
  def why(*args) = agent("why", args)
  def jobs(*args) = agent("jobs", args)
  def cancel(*args) = agent("cancel", args)

  # A job script on disk that no commit holds.
  def add_uncommitted_job(name, cadence)
    add_job(name, cadence)
    git.leave_uncommitted(name)
  end

  def job_project = @workspace.project_dir
  def job_checkout = FunCi::Jobs::Checkout.new(project: job_project, repository: git.repository)

  # stages: { "lint" => "completed", "fast" => "running", ... }, in the order they started.
  def record_run(sha, branch: "main", project: @workspace.project_dir, stages: {})
    run_id = FunCi::Persistence::PipelineRun.create(db, commit_hash: sha, branch: branch, project_path: project)
    FunCi::Persistence::PipelineRun.update_status(db, run_id, "running")
    stages.each { |stage, state| record_stage(run_id, stage, state) }
    run_id
  end

  # The commit's newest run begins its check against the trunk now, as the pipeline would record it.
  def start_trunk_check(sha)
    run = FunCi::Persistence::PipelineRun.find_by_commit(db, sha).first
    FunCi::Persistence::PipelineRun.trunk_started(db, run[:id], clock.now)
  end

  # The commit's newest run's trigger still runs its stages, as the pipeline records it until they are done.
  def stages_still_running(sha)
    run = FunCi::Persistence::PipelineRun.find_by_commit(db, sha).first
    FunCi::Persistence::PipelineRun.store_trigger_pid(db, run[:id], 4242)
  end

  # A fetch of the project's trunk, as the pipeline would record it.
  def record_trunk_fetch(fetched)
    FunCi::Persistence::TrunkFetches.new(db, @workspace.project_dir).finished(fetched, at: clock.now)
  end

  # A check of the commit against the trunk, as the pipeline would record it.
  def record_trunk_check(sha, merge, seen:, trunk_sha: TRUNK_SHA)
    FunCi::Persistence::TrunkChecks.new(db, @workspace.project_dir)
                                   .record(trunk_check(sha, merge, seen_at: seen,
                                                                   sha: trunk_sha), checked_at: clock.now)
  end

  # A stage of a recorded run finishing now, with the budget it was given,
  # as the pipeline would record it.
  def finish_stage(run_id, stage, state, budget: nil) = record_stage(run_id, stage, state, budget: budget)

  private

  def record_stage(run_id, stage, state, budget: nil)
    job_id = FunCi::Persistence::StageJob.create(db, pipeline_run_id: run_id, stage: stage, budget: budget)
    FunCi::Persistence::StageJob.update_status(db, job_id, "running")
    FunCi::Persistence::StageJob.update_status(db, job_id, state) unless state == "running"
  end

  def agent(command, args)
    out = StringIO.new
    context = FunCi::Agent::Context.new(db: db, git: git, io: FunCi::Pipeline::Io.new(stdout: out, stderr: out),
                                        clock: clock, pipeline: pipeline, trunk: trunk)
    code = FunCi::Agent::Commands.run(command, args, context)
    @outcome = Outcome.new(stdout: out.string, exit_code: code)
    code
  end
end
