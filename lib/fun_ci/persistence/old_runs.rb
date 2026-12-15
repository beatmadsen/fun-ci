# frozen_string_literal: true

require_relative "old_runs_scope"
require_relative "pipeline_run"
require_relative "raw_outputs"

module FunCi
  module Persistence
    # The final runs of one checkout beyond its newest `keep`, and what hangs on
    # them (acceptance-tests.md, AT-14.17): their stages and raw output, the
    # trunk checks of commits left with no run, and the hidden branches left
    # with none. A commit's runs go together, and only when every one of them
    # is beyond, so a commit that stays keeps its place (Arrival). Deleted a
    # transaction at a time of at most `batch` rows, each commit's newest run
    # first, so the first run, which gives it its place, goes last.
    class OldRuns
      BATCH = 100
      FINAL = OldRunsScope::FINAL
      # What one transaction took: the rows it deleted, and the stages among them.
      Taken = Data.define(:rows, :stages)

      def initialize(db, path, keep:, batch: BATCH)
        @db = db
        @path = path
        @keep = keep
        @batch = batch
      end

      # { "old run" => 1500, ... } of the kinds of row that would go.
      def counts
        now = current_scope
        counted = { "old run" => count(now.runs), "trunk check" => count(now.trunk_checks),
                    "hidden branch" => count(now.branches) }
        counted.select { |_label, rows| rows.positive? }
      end

      # The raw output files of the stages that would go.
      def raw_paths
        found = @db.execute("SELECT id FROM stage_jobs WHERE pipeline_run_id IN (#{current_scope.going})", binds)
        outputs.paths(found.flatten)
      end

      # Deletes it all, in no more transactions than the rows that would go as
      # it starts. A block is run between transactions.
      def delete
        turns.times do
          taken = @db.transaction(:immediate) { take(current_scope) }
          outputs.delete(taken.stages)
          return if taken.rows.zero?

          yield if block_given?
        end
      end

      private

      # A transaction takes one row at least, so there are no more than the rows that would go now.
      def turns
        now = current_scope
        stages = "stage_jobs WHERE pipeline_run_id IN (#{now.going})"
        [now.runs, stages, now.trunk_checks, now.branches].sum { |from| count(from) }
      end

      def binds = { "path" => @path, "keep" => @keep }
      def outputs = RawOutputs.beside(@db.filename("main"))
      def count(from) = @db.get_first_value("SELECT COUNT(*) FROM #{from}", binds)

      def current_scope
        board = PipelineRun::BOARD_BRANCHES
        OldRunsScope.new(PipelineRun.branch_heads(@db, limit: board, among: board).map { |run| run[:id] })
      end

      def take(scope)
        ids = chosen(scope)
        return take_orphans(scope) if ids.empty?

        stages = @db.execute("SELECT id FROM stage_jobs WHERE pipeline_run_id IN (#{ids.join(", ")})").flatten
        delete_runs(ids)
        Taken.new(rows: ids.size + stages.size, stages: stages)
      end

      # The newest runs that go and fit the batch with their stages; one run always goes.
      def chosen(scope)
        rows = @db.execute("SELECT id, (SELECT COUNT(*) FROM stage_jobs WHERE pipeline_run_id = pipeline_runs.id) " \
                           "FROM pipeline_runs WHERE id IN (#{scope.going}) ORDER BY id DESC LIMIT :batch",
                           binds.merge("batch" => @batch))
        left = @batch
        fitting = rows.take_while { |(_id, stages)| (left -= 1 + stages) >= 0 }
        (fitting.empty? ? rows.first(1) : fitting).map(&:first)
      end

      # The stages first: their foreign key has no cascade.
      def delete_runs(ids)
        listed = ids.join(", ")
        @db.execute("DELETE FROM stage_jobs WHERE pipeline_run_id IN " \
                    "(SELECT id FROM pipeline_runs WHERE id IN (#{listed}) AND #{FINAL})")
        @db.execute("DELETE FROM pipeline_runs WHERE id IN (#{listed}) AND #{FINAL}")
      end

      def take_orphans(scope)
        checks = orphans("trunk_checks", scope.trunk_checks, @batch)
        branches = orphans("hidden_branches", scope.branches, @batch - checks)
        Taken.new(rows: checks + branches, stages: [])
      end

      def orphans(table, from, limit)
        @db.execute("DELETE FROM #{table} WHERE rowid IN (SELECT rowid FROM #{from} LIMIT :limit)",
                    binds.merge("limit" => limit))
        @db.changes
      end
    end
  end
end
