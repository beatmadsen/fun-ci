# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/git_project"
require_relative "../../support/trigger_test_kit"
require "fun_ci/pipeline/workspaces"
require "fun_ci/pipeline/lock_file"

# With real git: a slot git can't check the commit out in, even made again
# (the commit's tree is gone), and the trigger says git's own reason and lets
# the slot go (acceptance-tests.md, AT-1.19). The settling is
# test_trigger_without_a_slot's; a slot made again, test_worktrees_remade's.
class TestTriggerWithoutASlotGit < Minitest::Test
  include TriggerTestKit

  def setup
    @project = GitProject.create
    @project.write_stage_scripts { "true" }
    first = @project.commit("Stages")
    FunCi::Pipeline::Workspaces.for(@project.dir, first).acquire(first).release
    @io = quiet_io
  end

  def teardown = @project.remove

  def test_should_say_git_s_reason
    trigger_without_a_slot

    assert_match(/couldn't be checked out: git worktree add .*unable to read tree/, @io.stderr.string)
  end

  def test_should_let_the_slot_go
    trigger_without_a_slot
    lock = FunCi::Pipeline::LockFile.take_if_free(slot_lock)

    assert lock
  ensure
    lock&.close
  end

  private

  def slot_lock = File.join(FunCi::Pipeline::Worktrees.new(@project.dir).root, "slot-0.lock")

  def tree_lost
    @project.write("value.txt", "second\n")
    second = @project.commit("second")
    tree = @project.git("rev-parse", "#{second}^{tree}").strip
    File.delete(File.join(@project.common_dir, "objects", tree[0, 2], tree[2..]))
    second
  end

  def trigger_without_a_slot
    second = tree_lost
    build_trigger(@project.dir, sha: second, io: @io, workspace: nil, command_runner: scripted_runner).run
  end
end
