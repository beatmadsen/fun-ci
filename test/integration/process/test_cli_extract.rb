# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/process_deadline"
require "open3"
require "tmpdir"

# AT-10.16: `fun-ci extract` in a process of its own, where nothing but the
# command's own code has loaded the extractors (test_extract_command.rb runs
# it in a process that has).
class TestCliExtract < Minitest::Test
  include ProcessDeadline

  FUN_CI = File.expand_path("../../../exe/fun-ci", __dir__)
  CONFIG = "evidence:\n  stages:\n    fast:\n      - use: grep\n        patterns: [\"ERROR\"]\n"

  def setup
    @dir = Dir.mktmpdir
    FileUtils.mkdir_p(File.join(@dir, ".fun-ci"))
    File.write(File.join(@dir, ".fun-ci", "config"), CONFIG)
    File.write(File.join(@dir, "failing-run.log"), "starting\nERROR: connection refused\n")
  end

  def teardown = FileUtils.rm_rf(@dir)

  def test_should_print_the_excerpt_its_extractors_find
    stdout, = within_deadline { run_fun_ci("extract", "fast", "--output", "failing-run.log") }

    assert_includes stdout, "from grep:\n  ERROR: connection refused\n"
  end

  private

  def run_fun_ci(*)
    env = { "TMPDIR" => @dir, "XDG_STATE_HOME" => File.join(@dir, "state") }
    Open3.capture3(env, RbConfig.ruby, FUN_CI, *, chdir: @dir, stdin_data: "", pgroup: true)
  end
end
