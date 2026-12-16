# frozen_string_literal: true

require_relative "../test_helper"
require "json"
require "tmpdir"
require "fun_ci/pipeline/stage_execution"
require "fun_ci/pipeline/trigger_params"
require_relative "../support/fake_stage_dir"
require_relative "../support/evidence_kit"

# A project's own extractor is told, in its context, the commit whose stage
# failed (contract/evidence/context.json). The project's settings are a file
# in the worktree.
class TestStageExecutionContext < Minitest::Test
  COMMIT = FunCi::Pipeline::Commit.new(sha: "abc1234", branch: "wip/retry")
  CONFIG = "evidence:\n  stages:\n    fast:\n      - run: extract\n"

  def setup
    @dir = Dir.mktmpdir
    FileUtils.mkdir_p(File.join(@dir, ".fun-ci"))
    File.write(File.join(@dir, ".fun-ci", "config"), CONFIG)
  end

  def teardown = FileUtils.remove_entry(@dir)

  def test_should_tell_a_project_s_extractor_the_commit_whose_stage_failed
    commands = EvidenceKit::FakeCommands.new
    FunCi::Pipeline::StageExecution.new(seams: seams(commands), dir: @dir, commit: COMMIT)
                                   .run("fast", "fast.sh abc1234", FakeRecorder.new, 1)

    assert_equal({ "sha" => "abc1234", "branch" => "wip/retry" }, JSON.parse(commands.given.first[:stdin])["commit"])
  end

  private

  def seams(commands)
    FunCi::Pipeline::Seams.new(command_runner: ->(_cmd, _env) { ["", FakeStatus.new(false, 1)] }, environment: {},
                               stage_dir: -> { FakeStageDir.new }, clock: -> { 0 },
                               extractor_runner: ->(**) { commands })
  end
end
