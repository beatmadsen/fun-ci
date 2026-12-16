# frozen_string_literal: true

require "time"
require_relative "due"
require_relative "state"
require_relative "../persistence/job_runs"

module FunCi
  module Jobs
    # Where a job stands: its project, the job, its latest run as job_runs
    # keeps it (nil while it never ran), and Due, which says whether the
    # next commit starts it and when it is due again.
    Standing = Data.define(:project, :job, :run, :due)

    class Standing
      def name = job.name
      def cadence = job.cadence
      def state = State.of(run)
      def needs_you? = State.needs_you?(state)
      def due_now? = due.now?
      def due_at = due.at

      # The commit its latest run tested; nil while the run waits its turn,
      # for which commit it will run is not known until it starts.
      def sha = state == "scheduled" ? nil : run&.dig(:commit_hash)

      # The commit its latest run is recorded with: the one that started it, even while it waits its turn.
      def started_by = run&.dig(:commit_hash)

      # When a run waiting its turn (Schedule) is to start; nil for any other.
      def starts_at = state == "scheduled" ? Time.parse(run[:started_at]) : nil
    end

    # Where each of `jobs` (Jobs::Job, which the caller lists) of a checkout (a
    # Checkout) stands at `now`, read once for the console, the agent commands
    # and the trigger.
    class Standings
      def initialize(db, checkout, jobs, now:)
        @db = db
        @checkout = checkout
        @jobs = jobs
        @now = now
      end

      # By name.
      def all
        runs = Persistence::JobRuns.new(@db, @checkout)
        @jobs.map { |job| standing(job, runs.latest(job.name)) }
      end

      private

      def standing(job, run)
        Standing.new(project: @checkout.project, job: job, run: run, due: Due.new(run, job.period, now: @now))
      end
    end
  end
end
