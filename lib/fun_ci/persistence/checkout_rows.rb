# frozen_string_literal: true

require "time"
require_relative "active_runs"
require_relative "active_jobs"
require_relative "raw_outputs"

module FunCi
  module Persistence
    # Everything the database and the raw output files keep of one checkout,
    # named by its path (acceptance-tests.md, AT-14.15): counted for the
    # dry run, and deleted a hundred rows to a transaction, so a stage's
    # write never waits long. Each transaction checks again that the
    # checkout is unused, so one that came back loses nothing more.
    class CheckoutRows
      BATCH = 100
      # `label` names one row of the table, nil where its rows are counted with another's.
      Table = Data.define(:name, :scope, :label)
      OWN = "project_path = ?"
      STAGES = Table.new("stage_jobs", "pipeline_run_id IN (SELECT id FROM pipeline_runs WHERE #{OWN})", nil)
      JOB_RUNS = Table.new("job_runs", OWN, "job run")
      # The stage rows go first: their foreign key has no cascade.
      TABLES = [
        STAGES,
        Table.new("pipeline_runs", OWN, "run"),
        JOB_RUNS,
        Table.new("trunk_checks", OWN, "trunk check"),
        Table.new("trunk_fetches", OWN, "trunk fetch claim"),
        Table.new("hidden_branches", OWN, "hidden branch"),
        Table.new("hidden_jobs", OWN, "hidden job")
      ].freeze
      # When a checkout last did anything: its runs, job runs and trunk checks.
      LAST_USES = [%w[pipeline_runs COALESCE(updated_at,created_at)], %w[job_runs COALESCE(completed_at,started_at)],
                   %w[trunk_checks checked_at]].freeze

      # The paths of the checkouts any table keeps rows of.
      def self.paths(db)
        own = TABLES.reject { |table| table.name == STAGES.name }
        selects = own.map { |table| "SELECT project_path FROM #{table.name}" }
        db.execute("SELECT DISTINCT project_path FROM (#{selects.join(" UNION ")}) WHERE project_path IS NOT NULL " \
                   "ORDER BY project_path").flatten
      end

      def initialize(db, path, batch: BATCH)
        @db = db
        @path = path
        @batch = batch
      end

      # { "run" => 4812, ... } of the kinds of row it has.
      def counts
        labelled = TABLES.select(&:label)
        counted = labelled.to_h { |table| [table.label, count(table)] }
        counted.select { |_label, rows| rows.positive? }
      end

      # When it last did anything, or nil when it never did.
      def newest
        stamps = LAST_USES.filter_map { |table, column| last_stamp(table, column) }
        stamps.map { |stamp| Time.parse(stamp) }.max
      end

      # The raw output files of its stage rows and its job runs.
      def raw_paths
        [*outputs.paths(ids(STAGES)), *job_outputs.paths(ids(JOB_RUNS))]
      end

      # Whether a run or job run of it is unfinished, or its newest row is not older than `older_than`.
      def in_use?(older_than)
        return true if unfinished?

        latest = newest
        !latest.nil? && latest >= older_than
      end

      # Deletes every row and raw file of it, unless it is in use (checked
      # again before each transaction), in no more transactions than the rows
      # it holds as it starts need. A block is run between transactions.
      # Answers :removed, or :in_use when it stopped for that reason.
      def delete(older_than:)
        turns.times do
          deleted = delete_batch(older_than)
          return :in_use if deleted.nil?
          return :removed if deleted < @batch

          yield if block_given?
        end
        :removed
      end

      private

      # A transaction for each full batch of the rows it holds now, and one for the rest.
      def turns = (TABLES.sum { |table| count(table) } / @batch) + 1

      def delete_batch(older_than)
        taken = @db.transaction(:immediate) { take_batch unless in_use?(older_than) }
        return nil if taken.nil?

        outputs.delete(taken[STAGES.name])
        job_outputs.delete(taken[JOB_RUNS.name])
        taken.values.sum(&:size)
      end

      def take_batch
        left = @batch
        TABLES.to_h do |table|
          taken = take(table, left)
          left -= taken.size
          [table.name, taken]
        end
      end

      def take(table, limit)
        found = @db.execute("SELECT rowid FROM #{table.name} WHERE #{table.scope} LIMIT ?", [@path, limit]).flatten
        @db.execute("DELETE FROM #{table.name} WHERE rowid IN (#{found.join(",")})") unless found.empty?
        found
      end

      def unfinished?
        [[ActiveRuns::ACTIVE, "pipeline_runs"], [ActiveJobs::ACTIVE, "job_runs"]].any? do |active, table|
          @db.get_first_value("SELECT 1 FROM #{table} WHERE #{OWN} AND #{active} LIMIT 1", [@path])
        end
      end

      def count(table) = @db.get_first_value("SELECT COUNT(*) FROM #{table.name} WHERE #{table.scope}", [@path])

      def last_stamp(table, column) = @db.get_first_value("SELECT MAX(#{column}) FROM #{table} WHERE #{OWN}", [@path])

      def ids(table) = @db.execute("SELECT rowid FROM #{table.name} WHERE #{table.scope}", [@path]).flatten

      def outputs = RawOutputs.beside(@db.filename("main"))
      def job_outputs = RawOutputs.for_jobs(@db.filename("main"))
    end
  end
end
