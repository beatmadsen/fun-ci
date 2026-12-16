# frozen_string_literal: true

require "time"
require_relative "../jobs/due"
require_relative "raw_outputs"
require_relative "active_jobs"
require_relative "job_run_scope"

module FunCi
  module Persistence
    # The runs of one checkout's daily and weekly jobs (architecture.md, Daily
    # and weekly jobs), apart from its pipeline runs: its repository's, which
    # every checkout of it shares (JobRunScope).
    class JobRuns
      COLUMNS = %i[id project_path job cadence commit_hash branch status started_at completed_at lock_file pid
                   group_pid exit_status signal output_tail evidence budget claimed_at].freeze
      SELECT = "SELECT #{COLUMNS.join(", ")} FROM job_runs AS run".freeze
      OWN = "WHERE #{JobRunScope::CONDITION}".freeze
      KEPT = 10

      # checkout: a Jobs::Checkout.
      def initialize(db, checkout)
        @db = db
        @checkout = checkout
      end

      # Records a run of `job` running, testing `commit` ({ sha:, branch: }),
      # and answers its id, when the job is due at `now`; nil otherwise. The
      # job's latest run is read and the new one written in one transaction,
      # so of two claims at once only one starts it. A claim forgets the
      # job's runs beyond the repository's newest 10. A block is given the id inside that
      # transaction, so what it records of the run (that it waits its turn)
      # is there the moment anyone else can read the run.
      def claim(job, commit:, lock_file:, now:, &then_record)
        @db.transaction(:immediate) do
          next nil unless Jobs::Due.new(latest(job.name), job.period, now: now).now?

          insert(job, commit, lock_file, now).tap { |id| claimed(job.name, id, then_record) }
        end
      end

      # Records the claimed run `id` waiting its turn to start at `at`
      # (Jobs::Schedule). A run began once it runs: began_at says when, and is
      # none while it waits its turn.
      def wait_until(id, at)
        changed("status = 'scheduled', started_at = ?, began_at = NULL WHERE id = ? AND status = 'running'",
                [stamp(at), id])
      end

      # Records the run `id` running from `now`, its turn come, testing the
      # commit `sha` (its branch's head by then), and answers how many runs
      # that was: none when it was cancelled while it waited, which keeps the
      # commit that started it.
      def start_turn(id, now, sha)
        changed("status = 'running', started_at = ?, began_at = ?, commit_hash = ? " \
                "WHERE id = ? AND status = 'scheduled'", [stamp(now), stamp(now), sha, id])
      end

      # The repository's newest job runs, newest first.
      def recent(limit:) = query("#{OWN} ORDER BY id DESC LIMIT ?", *own, limit)

      # The job's newest run in the repository, or nil when it never ran there.
      def latest(name) = query("#{OWN} AND job = ? ORDER BY id DESC LIMIT 1", *own, name).first

      # Records failed the job's runs still running, whose process is known to be gone.
      def died(name) = ActiveJobs.running_of(@db, @checkout, name).each { |id| ActiveJobs.died(@db, id) }

      private

      def insert(job, commit, lock_file, now)
        @db.execute("INSERT INTO job_runs (project_path, repository, job, cadence, commit_hash, branch, status, " \
                    "started_at, claimed_at, began_at, lock_file) VALUES (?, ?, ?, ?, ?, ?, 'running', ?, ?, ?, ?)",
                    [@checkout.project, @checkout.repository, job.name, job.cadence, commit[:sha], commit[:branch],
                     *[stamp(now)] * 3, lock_file])
        @db.last_insert_row_id
      end

      def claimed(name, id, then_record)
        forget_beyond(name)
        then_record&.call(id)
      end

      def changed(assignments, params)
        @db.execute("UPDATE job_runs SET #{assignments}", params)
        @db.changes
      end

      def forget_beyond(name)
        ids = @db.execute("SELECT id FROM job_runs AS run #{OWN} AND job = ? ORDER BY id DESC LIMIT -1 OFFSET ?",
                          [*own, name, KEPT]).flatten
        @db.execute("DELETE FROM job_runs WHERE id IN (#{ids.map { "?" }.join(", ")})", ids) if ids.any?
        RawOutputs.for_jobs(@db.filename("main")).delete(ids)
      end

      def stamp(time) = time.utc.iso8601(3)
      def own = JobRunScope.params(@checkout)

      def query(clause, *params)
        @db.execute("#{SELECT} #{clause}", params).map { |row| COLUMNS.zip(row).to_h }
      end
    end
  end
end
