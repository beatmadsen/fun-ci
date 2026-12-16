# frozen_string_literal: true

require "stringio"
require "tmpdir"
require "fileutils"
require "fun_ci/pipeline/trigger"
require "fun_ci/persistence/database"
require "fun_ci/persistence/pipeline_recorder"
require "fun_ci/persistence/pipeline_run"
require_relative "scripted_project"
require_relative "trigger_workspace"
require_relative "../support/trigger_test_kit"
require_relative "../support/fake_trunk"

# Acceptance test client for the Trigger CLI: tests say what the user does
# and what they see, and this client knows how the Trigger is wired.
class TriggerCliClient
  # seams: command_runner, background_launcher, recorder, environment (the
  # stages' environment) and process_table (none listed, unless a test gives
  # it), where a test gives them.
  def self.open(**seams) = new(TriggerWorkspace.create, **seams.compact)

  def initialize(workspace, **seams)
    @workspace = workspace
    @seams = { background_launcher: ->(**) {}, recorder: FunCi::Persistence::DbRecorder.new(workspace.db),
               trunk: FakeTrunk::NONE, process_table: -> { [] }, **seams }
  end

  attr_reader :workspace

  def close = @workspace.close
  def db = @workspace.db
  def project_dir = @workspace.project_dir
  def exit_code = @outcome.exit_code
  def stdout = @outcome.stdout
  def stderr = @outcome.stderr

  # The action the user takes: commit (or push) on a branch. `files` may
  # give the stage scripts' bodies (scripts:) and .fun-ci/config (config:).
  def trigger(commit_hash:, branch:, commit_resolver: nil, **files)
    ScriptedProject.new(project_dir).write(files.fetch(:scripts, {}))
    File.write(File.join(project_dir, ".fun-ci", "config"), files[:config]) if files[:config]
    run_trigger(project_dir, FunCi::Pipeline::Commit.new(sha: commit_hash, branch: branch), commit_resolver)
  end

  # Invoke the trigger CLI with missing or invalid arguments.
  def trigger_raw(args: [])
    io = FunCi::Pipeline::Io.new(stdout: StringIO.new, stderr: StringIO.new)
    capture(FunCi::Pipeline::Trigger.run_from_args(args, io: io), io)
  end

  def trigger_without_fun_ci_folder(commit_hash:, branch:)
    in_other_project(commit_hash, branch) { |_project| nil }
  end

  # missing_script is one of the four stage scripts, e.g. "build.sh".
  def trigger_with_missing_script(commit_hash:, branch:, missing_script:)
    in_other_project(commit_hash, branch) { |project| project.write.then { project.remove(missing_script) } }
  end

  def trigger_with_nonexecutable_script(commit_hash:, branch:, script:)
    in_other_project(commit_hash, branch) { |project| project.write.then { project.chmod(script, 0o644) } }
  end

  # The slow suite needs a synchronous launcher for these two.
  def ran?(script_name) = ScriptedProject.new(project_dir).ran?(script_name)
  def script_arguments_for(script_name) = ScriptedProject.new(project_dir).arguments_for(script_name)

  def success? = exit_code.zero?
  def failed? = !success?
  def pipeline_runs_for(commit_hash:) = FunCi::Persistence::PipelineRun.find_by_commit(db, commit_hash)
  def store_pid_for_run(run_id, pid) = FunCi::Persistence::PipelineRun.store_pid(db, run_id, pid)

  STAGE_JOB_COLUMNS = %i[id pipeline_run_id stage status started_at completed_at].freeze

  def stage_jobs_for(pipeline_run_id:)
    rows = db.execute("SELECT #{STAGE_JOB_COLUMNS.join(", ")} FROM stage_jobs WHERE pipeline_run_id = ? ORDER BY id",
                      [pipeline_run_id])
    rows.map { |row| STAGE_JOB_COLUMNS.zip(row).to_h }
  end

  private

  def in_other_project(commit_hash, branch)
    Dir.mktmpdir("fun-ci-test") do |dir|
      yield ScriptedProject.new(dir)
      run_trigger(dir, FunCi::Pipeline::Commit.new(sha: commit_hash, branch: branch))
    end
  end

  # A temp dir is no git repository, so commits are valid unless a test says otherwise.
  def run_trigger(project_dir, commit, commit_resolver = nil)
    io = FunCi::Pipeline::Io.new(stdout: StringIO.new, stderr: StringIO.new)
    given = { slow_turns: FakeSlowTurns.new, clock: -> { 0 }, **@seams,
              workspace: FunCi::Pipeline::InPlace.new(project_dir),
              commit_resolver: commit_resolver || ->(sha) { sha } }
    seams = FunCi::Pipeline::Seams.new(**given)
    capture(FunCi::Pipeline::Trigger.new(project: project_dir, commit: commit, io: io, seams: seams).run, io)
  end

  def capture(exit_code, io)
    @outcome = TriggerTestKit::Outcome.new(exit_code, io.stdout.string, io.stderr.string)
  end
end
