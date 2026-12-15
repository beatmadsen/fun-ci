# frozen_string_literal: true

require_relative "folders"
require_relative "locks"
require_relative "site"
require_relative "../persistence/job_runs"
require_relative "../persistence/job_recorder"
require_relative "../pipeline/stage_execution"
require_relative "../pipeline/no_slot"
require_relative "../pipeline/trigger_params"
require_relative "../evidence/document"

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
        @seams = seams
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
        waits = at > now
        id = runs.claim(@job, commit: @commit.to_h, lock_file: slot.lock_file, now: now) do |run|
          scheduled(run, at) if waits
        end
        id && (!waits || turn_came?(id, at - now) ? execute(slot, id) : id)
      end

      # Waits `seconds` for the run's turn, the lock held; false when it was
      # cancelled meanwhile.
      def turn_came?(id, seconds)
        @site.wait.call(seconds)
        runs.start_turn(id, @site.clock.call).positive?
      end

      # Scheduled from the moment it is claimed, and this process recorded, so
      # a cancel stops it while it waits.
      def scheduled(id, at)
        recorder.started_by(id, Process.pid, budget: budget)
        runs.wait_until(id, at)
      end

      # A job whose worktree git or the disk refused never ran; anything else
      # that stops it is evidence fun-ci couldn't collect.
      def execute(slot, id)
        started(slot, id)
        execution(slot).run(@job.stage, command(slot.path), recorder, id)
        id
      rescue Pipeline::NoSlot => e
        failed(id, Evidence::Document.unrun(e.reason))
      rescue StandardError => e
        failed(id, Evidence::Document.broken(e.message))
      end

      def started(slot, id)
        recorder.started_by(id, Process.pid, budget: budget)
        Pipeline::NoSlot.unless_refused { @site.worktrees.check_out(slot.path, @commit.sha) }
      end

      # The script holds the job's lock too, so the job reads as alive while
      # any of it runs, its runner gone or not.
      # A day for every job, unless a test says otherwise.
      def seams = @seams.with(time_budgets: { @job.stage => Job::BUDGET }.merge(@seams.time_budgets))
      def budget = seams.budgets[@job.stage]

      def execution(slot)
        Pipeline::StageExecution.new(seams: seams, dir: slot.path, commit: @commit,
                                     launching: { env: { "FUN_CI_JOB" => @job.name }, held: [slot.lock],
                                                  priority: seams.priorities.job })
      end

      # The commit's own copy of the script when it has one, as a pipeline's stages are.
      def command(dir)
        committed = File.join(dir, ".fun-ci", @job.cadence, "#{@job.name}.sh")
        (File.exist?(committed) ? @job.with(script: committed) : @job).command(@commit.sha)
      end

      # Whatever stopped the run, so it isn't left running: a run left running
      # is only found dead once its lock is free, and then says nothing of why.
      def failed(id, evidence)
        recorder.keep_evidence(id, evidence)
        recorder.end_stage(id, "failed")
        id
      end
    end
  end
end
