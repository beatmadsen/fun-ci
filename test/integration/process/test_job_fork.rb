# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/git_project"
require_relative "../../support/process_deadline"
require_relative "../../support/fifo"
require "fun_ci/jobs/folders"
require "fun_ci/jobs/job_fork"
require "fun_ci/pipeline/priorities"
require "fun_ci/persistence/database"
require "fun_ci/persistence/job_runs"
require "fun_ci/jobs/checkout"
require "fun_ci/pipeline/repository_record"

# Each due job of the project starts in a process of its own, which runs it
# in the job's own worktree (acceptance-tests.md, AT-13.7, AT-13.8). Only what
# crosses the fork is here: what the job is told, which jobs are due and
# what a run records are each pinned where they are decided
# (test_job_run.rb, test_due_jobs.rb, test_job_recorder.rb), and that the
# post-commit hook's `trigger --background` starts them, and their runs are
# recorded completed, in test_pipeline_forker_jobs.rb.
class TestJobFork < Minitest::Test
  include ProcessDeadline

  # A Ruby that starts without the gems Bundler's RUBYOPT would load into it: several times faster.
  BARE_RUBY = "env -u RUBYOPT ruby --disable-gems"
  # What the job's script writes down: where it runs, its session and its process group.
  TOLD = "$(pwd -P) $(#{BARE_RUBY} -e 'print Process.getsid, %( ), Process.getpgrp')".freeze

  def setup
    @dir = Dir.mktmpdir("job-fork")
    @db_path = File.join(@dir, "db.sqlite3")
    FunCi::Persistence::Database.connection(@db_path).tap { |db| FunCi::Persistence::Database.migrate!(db) }.close
    @sha = project_with_a_daily_job
  end

  def project_with_a_daily_job
    @project = GitProject.create
    @project.write(".fun-ci/daily/mutation.sh", "#!/bin/sh\necho \"#{TOLD}\" > '#{seen}'\n", mode: 0o755)
    @project.commit("Add a daily job")
  end

  def teardown
    FileUtils.rm_rf(@dir)
    @project.remove
  end

  def test_should_run_the_job_in_its_own_worktree
    forked_to_the_end

    assert_equal File.realpath(File.join(jobs_root, "mutation")), told[:worktree]
  end

  # So that closing the terminal of the commit doesn't end a job that can run for hours.
  def test_should_run_the_job_in_a_session_of_its_own
    forked_to_the_end

    refute_equal Process.getsid.to_s, told[:session]
  end

  def test_should_record_the_process_group_the_job_s_script_runs_in
    forked_to_the_end

    assert_equal told[:group].to_i, latest[:group_pid]
  end

  # As when mutineer runs the tests: $stdout and $stderr are StringIOs, not the process's own streams.
  def test_should_run_the_job_while_the_caller_s_streams_are_no_files
    capture_io { forked_to_the_end }

    assert_path_exists seen
  end

  # So that fun-ci can tell the folder's repository once it is gone (AT-14.2).
  def test_should_name_the_repository_in_the_project_folder_the_job_runs_from
    forked_to_the_end

    assert_equal @project.common_dir, FunCi::Pipeline::RepositoryRecord.read(File.dirname(jobs_root))
  end

  # Its runner gone, a job's script still runs in the job's worktree, so the
  # job must not read as dead and start again there (code review, finding 1).
  def test_should_keep_the_job_s_lock_held_while_its_script_outlives_its_runner
    state = Fifo.open(File.join(@dir, "lock-state")) { |lock_state| said_once_its_runner_is_gone(lock_state) }

    assert_equal "held\n", state
  end

  private

  # The line the job's script writes on `lock_state` once it has killed its runner.
  def said_once_its_runner_is_gone(lock_state)
    @sha = job_that_kills_its_runner(lock_state.path)
    forked_to_the_end
    flunk "No job started, so none writes the lock's state" unless latest
    within_deadline { lock_state.line }
  end

  def jobs_root = FunCi::Pipeline::Worktrees.new(@project.dir).jobs_root

  # What the job's script wrote down (TOLD), by name.
  def told = %i[worktree session group].zip(File.read(seen).split).to_h

  # A job whose script kills the process running it, waits until it is gone
  # (this process reaps it), then says in a line on `fifo` whether the job's
  # lock is still held.
  def job_that_kills_its_runner(fifo)
    lock = %("#{File.join(jobs_root, "mutation.lock")}")
    look = "#{BARE_RUBY} -e 'puts(File.open(ARGV[0]).flock(File::LOCK_EX | File::LOCK_NB) ? \"free\" : \"held\")'"
    gone = "while kill -0 $PPID 2>/dev/null; do sleep 0.01; done"
    @project.write(".fun-ci/daily/mutation.sh", "#!/bin/sh\nkill -9 $PPID\n#{gone}\n#{look} #{lock} > '#{fifo}'\n",
                   mode: 0o755)
    @project.commit("A job that outlives its runner")
  end

  def seen = File.join(@dir, "seen")

  # The job's process inherits a pipe this holds, whose end comes when it
  # has exited. The job's script holds none of it: its runner's descriptors
  # close on exec. It runs at the test's own priority: a job's own lets the
  # parallel workers starve it past the deadline (test_job_priority.rb pins it).
  def forked_to_the_end
    ended, held = IO.pipe
    job = FunCi::Jobs::Folders.new(project).jobs.first
    FunCi::Jobs::JobFork.new(project: project, db_path: @db_path, priorities: FunCi::Pipeline::Priorities::NONE)
                        .start(job, FunCi::Pipeline::Commit.new(sha: @sha, branch: "main"))
    held.close
    within_deadline { ended.read }
  end

  def project = Dir.chdir(@project.dir) { Dir.pwd }

  def checkout
    FunCi::Jobs::Checkout.new(project: project, repository: FunCi::Pipeline::Worktrees.new(project).repository)
  end

  def latest
    db = FunCi::Persistence::Database.connection(@db_path)
    FunCi::Persistence::JobRuns.new(db, checkout).latest("mutation")
  ensure
    db&.close
  end
end
