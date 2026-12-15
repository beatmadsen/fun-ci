# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/open_descriptors"
require_relative "../../support/body_script"
require_relative "../../support/process_deadline"
require "fun_ci/trunk/fetch"

# The fetch's shell says git's exit code on a pipe git never holds, so a
# helper git leaves behind can't keep the pipe open: a shell killed before
# it said a code is read as stopped at once, not at the deadline. A fetch
# that never ran leaves the pipe closed.
class TestTrunkFetchStatus < Minitest::Test
  include ProcessDeadline
  include OpenDescriptors

  ORIGIN_MAIN = FunCi::Trunk::Ref.new(remote: "origin", branch: "main")
  FAILING_TO_RECORD = ->(_pid) { raise IOError, "database is locked" }

  def setup = @dir = Dir.mktmpdir
  def teardown = FileUtils.rm_rf(@dir)

  def test_should_find_the_fetch_stopped_when_its_shell_died_with_git_s_helper_still_running
    git = %(sleep 30 >/dev/null 2>&1 & kill -KILL "$PPID")
    BodyScript.write(File.join(@dir, "bin", "git"), git)

    assert_equal FunCi::Trunk::Fetch::STOPPED, fetched.error
  end

  def test_should_leave_no_pipe_open_when_the_caller_failed_to_take_the_fetch_s_pid
    fetcher = FunCi::Trunk::Fetch.new(@dir, env: {})

    assert_equal(0, descriptors_left_by { assert_raises(IOError) { fetcher.start(ORIGIN_MAIN, &FAILING_TO_RECORD) } })
  end

  private

  def fetched
    env = { "PATH" => "#{@dir}/bin:#{ENV.fetch("PATH")}", "GIT_SSH_COMMAND" => "ssh" }
    fetcher = FunCi::Trunk::Fetch.new(@dir, env: env)
    begun = fetcher.start(ORIGIN_MAIN)
    within_deadline { fetcher.finish(begun, deadline: 5) }.tap { fetcher.release(begun) }
  end
end
