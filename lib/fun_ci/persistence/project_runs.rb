# frozen_string_literal: true

require_relative "pipeline_run"

module FunCi
  module Persistence
    # The runs of one project. Every project records its runs in the same
    # database, so each query is scoped to the project's path.
    class ProjectRuns
      HOLDING_OUTPUT = "(output_tail IS NOT NULL OR failures IS NOT NULL OR evidence IS NOT NULL)"

      def initialize(db, project)
        @db = db
        @project = project
      end

      def latest_of_commit(sha) = query("AND commit_hash = ? ORDER BY id DESC LIMIT 1", sha).first

      # The commit of the first run on the same branch after this one, if any.
      def superseded_by(run)
        query("AND branch = ? AND id > ? ORDER BY id LIMIT 1", run[:branch], run[:id]).first&.fetch(:commit_hash)
      end

      # The newest runs first, on one branch when one is named.
      def recent(limit:, branch: nil)
        return query("ORDER BY id DESC LIMIT ?", limit) unless branch

        query("AND branch = ? ORDER BY id DESC LIMIT ?", branch, limit)
      end

      # Drops the kept output, the evidence and an older fun-ci's failures of every
      # run but the project's newest `keep`, and marks their stages pruned.
      def forget_output(keep:)
        @db.execute("UPDATE stage_jobs SET output_tail = NULL, failures = NULL, evidence = NULL, pruned = 1 " \
                    "WHERE pipeline_run_id IN " \
                    "(SELECT id FROM pipeline_runs WHERE project_path = ? ORDER BY id DESC LIMIT -1 OFFSET ?)",
                    [@project, keep])
      end

      # The stages of every run but the project's newest `keep`.
      def stage_ids_beyond(keep:)
        @db.execute("SELECT id FROM stage_jobs WHERE pipeline_run_id IN " \
                    "(SELECT id FROM pipeline_runs WHERE project_path = ? ORDER BY id DESC LIMIT -1 OFFSET ?)",
                    [@project, keep]).flatten
      end

      # How many stages of runs but the project's newest `keep` still hold what forget_output drops,
      # whatever they are marked: an older fun-ci marked stages pruned and kept their evidence.
      def stages_holding_output_beyond(keep:)
        @db.get_first_value("SELECT COUNT(*) FROM stage_jobs WHERE #{HOLDING_OUTPUT} AND pipeline_run_id IN " \
                            "(SELECT id FROM pipeline_runs WHERE project_path = ? ORDER BY id DESC LIMIT -1 OFFSET ?)",
                            [@project, keep])
      end

      private

      def query(clause, *params)
        @db.execute("#{PipelineRun::SELECT} WHERE project_path = ? #{clause}", [@project, *params])
           .map { |row| PipelineRun::COLUMNS.zip(row).to_h }
      end
    end
  end
end
