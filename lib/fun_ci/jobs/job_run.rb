# frozen_string_literal: true

require_relative "folders"
require_relative "job_execution"
require_relative "locks"
require_relative "site"
require_relative "../persistence/job_runs"
require_relative "../persistence/job_recorder"
require_relative "../pipeline/trigger_params"

module FunCi
  module Jobs
    # One run of a job, in the process that runs it (design.md, Daily and
    # weekly jobs): with the job's lock held, a run left running is known to
    # be dead and is recorded failed, then the run is claimed if the job is
    # due, waits its turn if it has one (Schedule), and the job runs on the
    # commit in its own worktree, recorded as a stage is.
    class JobRun
      def initialize(job, commit, site, seams)
        @job = job
        @commit = commit
        @site = site
        @execution = JobExecution.new(job, site, seams)
      end

      # The run's id, or nil when another process runs the job or it isn't due.
      # at: when its turn to start comes (Schedule); now when nil.
      def start(at: nil)
        slot = @site.locks.take(@job.name)
        slot && holding(slot) { claimed(slot, at || @site.clock.call) }
      end

      private

      def runs = Persistence::JobRuns.new(@site.db, @site.checkout)
      def recorder = Persistence::JobRecorder.new(@site.db)

      def holding(slot)
        yield
      ensure
        slot.release
      end

      def claimed(slot, at)
        runs.died(@job.name)
        now = @site.clock.call
        at > now ? waited(slot, at, now) : at_once(slot, now)
      end

      def at_once(slot, now)
        commit = head
        id = runs.claim(@job, commit: commit.to_h, lock_file: slot.lock_file, now: now)
        id && @execution.run(slot, id, commit)
      end

      def waited(slot, at, now)
        id = runs.claim(@job, commit: @commit.to_h, lock_file: slot.lock_file, now: now) { |run| scheduled(run, at) }
        id && turn(slot, id, at - now)
      end

      # Waits `seconds` for the run's turn, the lock held, then runs the
      # branch's head unless the run was cancelled meanwhile.
      def turn(slot, id, seconds)
        @site.wait.call(seconds)
        commit = head
        began = runs.start_turn(id, @site.clock.call, commit.sha).positive?
        began ? @execution.run(slot, id, commit) : id
      end

      # The branch's head as git has it now (AT-13.35); the commit that
      # started the job on a detached HEAD, or once its branch is gone.
      def head
        return @commit if @commit.branch == Pipeline::Commit::DETACHED

        sha = @site.worktrees.head(@commit.branch)
        sha ? Pipeline::Commit.new(sha: sha, branch: @commit.branch) : @commit
      end

      # Scheduled from the moment it is claimed, and this process recorded, so
      # a cancel stops it while it waits.
      def scheduled(id, at)
        recorder.started_by(id, Process.pid, budget: @execution.budget)
        runs.wait_until(id, at)
      end
    end
  end
end
