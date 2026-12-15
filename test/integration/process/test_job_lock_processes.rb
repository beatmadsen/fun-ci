# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/job_run_kit"
require_relative "../../support/process_deadline"
require_relative "../../support/body_script"
require "rbconfig"

# A job runs once at a time across processes: while another process holds
# the job's lock, a run starts nothing (acceptance-tests.md, AT-13.5).
class TestJobLockProcesses < Minitest::Test
  include JobRunKit
  include ProcessDeadline

  # Takes the job's lock, says so, and holds it until its input ends.
  HOLDER = <<~RUBY
    require "fileutils"
    FileUtils.mkdir_p(File.dirname(ARGV[0]))
    lock = File.open(ARGV[0], File::RDWR | File::CREAT)
    lock.flock(File::LOCK_EX)
    puts "held"
    $stdout.flush
    $stdin.read
  RUBY

  def test_should_start_nothing_while_another_process_holds_the_job_s_lock
    started = holding_in_another_process { run_job }

    assert_nil started
  end

  def test_should_run_the_job_once_the_other_process_let_go
    holding_in_another_process { nil }

    refute_nil run_job
  end

  # The child inherits the lock the script holds, and would keep the job
  # running, never due again, as long as it lived (acceptance-tests.md, AT-14.8).
  def test_should_free_the_job_s_lock_when_its_script_left_a_child
    leave_a_child_behind

    File.open(File.join(locks_root, "mutation.lock")) do |lock|
      assert_equal(0, within_deadline { lock.flock(File::LOCK_EX) })
    end
  end

  private

  # Runs the job for real, its script starting a child that outlives it: a
  # subshell, which keeps the script's command line, naming the test's temp
  # root, so the guards find it if it is left running. At the test's own
  # priority: at a job's own the machine's other work starves its script.
  def leave_a_child_behind
    File.delete(File.join(project, ".fun-ci", "daily", "mutation.sh"))
    BodyScript.write(File.join(project, ".fun-ci", "daily", "mutation.sh"), "(sleep 300; :) >/dev/null 2>&1 &")
    seams = FunCi::Pipeline::Seams.new(stage_dir: -> { FakeStageDir.new }, priorities: FunCi::Pipeline::Priorities::NONE)
    within_deadline { FunCi::Jobs::JobRun.new(job, FunCi::Pipeline::Commit.new(sha: SHA, branch: "main"), site, seams).start }
  end

  # The block's value, run while another process holds the job's lock; it lets go and is waited for after.
  # A process of its own, not a fork, which would inherit the test's open database connection.
  def holding_in_another_process
    holder = IO.popen([RbConfig.ruby, "-e", HOLDER, File.join(locks_root, "mutation.lock")], "r+")
    within_deadline { holder.gets }
    yield
  ensure
    holder&.close_write
    within_deadline { holder&.close }
  end
end
