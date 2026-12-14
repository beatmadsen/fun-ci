# frozen_string_literal: true

require_relative "active_runs"

module FunCi
  module Persistence
    # Which rows of a checkout go with its old runs (OldRuns), as SQL on the
    # named binds `path` and `keep`: the runs beyond its newest `keep` final
    # ones, but not a commit with a run that stays, nor `heads`, the ids of the
    # newest runs of the branches the board shows.
    class OldRunsScope
      FINAL = "NOT (#{ActiveRuns::ACTIVE})".freeze
      BEYOND = "SELECT id FROM pipeline_runs WHERE project_path = :path AND #{FINAL} " \
               "ORDER BY id DESC LIMIT -1 OFFSET :keep".freeze
      MATE = "SELECT 1 FROM pipeline_runs AS mate WHERE mate.project_path = run.project_path " \
             "AND mate.branch IS run.branch AND mate.commit_hash IS run.commit_hash"

      def initialize(heads)
        @heads = heads.empty? ? "NULL" : heads.join(", ")
      end

      # The ids of the runs that go.
      def going
        "SELECT run.id FROM pipeline_runs AS run WHERE run.project_path = :path AND run.id IN (#{BEYOND}) " \
          "AND NOT EXISTS (#{MATE} AND (mate.id NOT IN (#{BEYOND}) OR mate.id IN (#{@heads})))"
      end

      # A table and its condition, for the runs, trunk checks and hidden
      # branches that go: those of a commit or branch with no run left.
      def runs = "pipeline_runs WHERE id IN (#{going})"
      def trunk_checks = orphan("trunk_checks", "commit_hash")
      def branches = orphan("hidden_branches", "branch")

      private

      def orphan(table, column)
        "#{table} AS held WHERE held.project_path = :path AND NOT EXISTS (SELECT 1 FROM pipeline_runs AS run " \
          "WHERE run.project_path = :path AND run.#{column} = held.#{column} AND run.id NOT IN (#{going}))"
      end
    end
  end
end
