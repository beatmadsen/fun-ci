# frozen_string_literal: true

require_relative "job"
require_relative "site"
require_relative "../persistence/job_recorder"
require_relative "../pipeline/stage_execution"
require_relative "../pipeline/no_slot"
require_relative "../pipeline/trigger_params"
require_relative "../evidence/document"

module FunCi
  module Jobs
    # A claimed job run's work, in the slot its lock holds: checked out at the
    # commit it is given, run like a stage and recorded as one.
    class JobExecution
      def initialize(job, site, seams)
        @job = job
        @site = site
        @seams = seams
      end

      # A day for every job, unless a test says otherwise.
      def budget = seams.budgets[@job.stage]

      # A job whose worktree git or the disk refused never ran; anything else
      # that stops it is evidence fun-ci couldn't collect.
      def run(slot, id, commit)
        started(slot, id, commit)
        execution(slot, commit).run(@job.stage, command(slot.path, commit), recorder, id)
        id
      rescue Pipeline::NoSlot => e
        failed(id, Evidence::Document.unrun(e.reason))
      rescue StandardError => e
        failed(id, Evidence::Document.broken(e.message))
      end

      private

      def recorder = Persistence::JobRecorder.new(@site.db)

      def started(slot, id, commit)
        recorder.started_by(id, Process.pid, budget: budget)
        Pipeline::NoSlot.unless_refused { @site.worktrees.check_out(slot.path, commit.sha) }
      end

      def seams = @seams.with(time_budgets: { @job.stage => Job::BUDGET }.merge(@seams.time_budgets))

      # The script holds the job's lock too, so the job reads as alive while
      # any of it runs, its runner gone or not.
      def execution(slot, commit)
        Pipeline::StageExecution.new(seams: seams, dir: slot.path, commit: commit,
                                     launching: { env: { "FUN_CI_JOB" => @job.name }, held: [slot.lock],
                                                  priority: seams.priorities.job })
      end

      # The commit's own copy of the script when it has one, as a pipeline's stages are.
      def command(dir, commit)
        committed = File.join(dir, ".fun-ci", @job.cadence, "#{@job.name}.sh")
        (File.exist?(committed) ? @job.with(script: committed) : @job).command(commit.sha)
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
