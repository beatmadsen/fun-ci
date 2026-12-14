# frozen_string_literal: true

require "time"
require_relative "../persistence/active_jobs"
require_relative "../persistence/raw_outputs"

module FunCi
  module Leftovers
    # A job's rows in a repository (architecture.md, State and its
    # lifetimes): its job runs, which name the repository, whichever checkout
    # recorded them, or, kept before runs named it, one of its checkouts
    # (Persistence::JobRunScope); with their raw output; and its checkouts'
    # hidden rows. While one of its runs is unfinished, none of them goes.
    class JobRows
      # Rows of a table, as a WHERE clause and its parameters.
      Scope = Data.define(:sql, :params)

      attr_reader :repository

      # db: the database, or nil where there is none; repository: the git
      # common directory, as job runs name it; checkouts: the paths of its
      # checkouts, as older job runs and hidden rows name them.
      def initialize(db, name, repository:, checkouts:)
        @db = db
        @name = name
        @repository = repository
        @checkouts = checkouts
      end

      def runs
        return 0 unless @db

        scope = job_runs
        @db.get_first_value("SELECT COUNT(*) FROM job_runs WHERE #{scope.sql}", scope.params)
      end

      # When a run of it last started or ended, or nil when none did.
      def latest
        return unless @db

        scope = job_runs
        stamp = @db.get_first_value("SELECT MAX(COALESCE(completed_at, started_at)) FROM job_runs WHERE #{scope.sql}",
                                    scope.params)
        stamp && Time.parse(stamp)
      end

      # Deletes them in one transaction, each DELETE checking again that none
      # of the job's runs is unfinished, then the runs' raw output.
      def delete
        return unless @db

        ids = @db.transaction(:immediate) { deleted(job_runs) }
        Persistence::RawOutputs.for_jobs(@db.filename("main")).delete(ids)
      end

      private

      def deleted(runs)
        settled = settled(runs)
        ids = @db.execute("SELECT id FROM job_runs WHERE #{runs.sql} AND #{settled}", runs.params * 2).flatten
        @db.execute("DELETE FROM job_runs WHERE #{runs.sql} AND #{settled}", runs.params * 2)
        forget_hidden(settled, runs.params)
        ids
      end

      def forget_hidden(settled, runs_params)
        hidden = by_checkout
        @db.execute("DELETE FROM hidden_jobs WHERE #{hidden.sql} AND #{settled}", hidden.params + runs_params)
      end

      def settled(runs) = "NOT EXISTS (SELECT 1 FROM job_runs WHERE #{runs.sql} AND #{Persistence::ActiveJobs::ACTIVE})"

      # The repository's runs where runs name it; in a database fun-ci 2.5
      # left, which the dry run reads unmigrated, its checkouts' runs.
      def job_runs = repository_named? ? by_repository : by_checkout

      def repository_named? = @db.execute("PRAGMA table_info(job_runs)").any? { |column| column[1] == "repository" }

      def by_repository
        Scope.new("job = ? AND (repository = ? OR (repository IS NULL AND project_path IN (#{checkouts})))",
                  [@name, @repository, *@checkouts])
      end

      def by_checkout = Scope.new("job = ? AND project_path IN (#{checkouts})", [@name, *@checkouts])
      def checkouts = (["?"] * @checkouts.size).join(", ")
    end
  end
end
