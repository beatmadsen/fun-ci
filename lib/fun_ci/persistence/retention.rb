# frozen_string_literal: true

require_relative "project_runs"
require_relative "raw_outputs"
require_relative "stage_job"

module FunCi
  module Persistence
    # How long fun-ci keeps what failed stages left, applied when a run
    # starts: the evidence for a project's 50 newest runs, the raw output for
    # its 10 newest, and no raw output whose stage row is gone.
    module Retention
      KEPT_RUNS = 50
      KEPT_RAW = 10

      # What trim would drop of a project: the stages whose evidence is kept
      # past its newest 50 runs, and the raw output files past its newest 10.
      Backlog = Data.define(:evidence_stages, :raw_paths)

      def self.backlog(db, project)
        runs = ProjectRuns.new(db, project)
        raw = RawOutputs.beside(db.filename("main"))
        Backlog.new(evidence_stages: runs.stages_holding_output_beyond(keep: KEPT_RUNS),
                    raw_paths: raw.paths(runs.stage_ids_beyond(keep: KEPT_RAW)))
      end

      # As a run starts: the project's backlog, and every raw output whose stage row is gone.
      def self.apply(db, project)
        trim(db, project)
        RawOutputs.beside(db.filename("main")).keep_only(StageJob.ids(db))
      end

      # Drops the project's backlog alone, as Leftovers::Kinds::OldRuns lists
      # it; a raw output whose stage row is gone is Leftovers::Kinds::StrayOutputs'.
      def self.trim(db, project)
        runs = ProjectRuns.new(db, project)
        runs.forget_output(keep: KEPT_RUNS)
        RawOutputs.beside(db.filename("main")).delete(runs.stage_ids_beyond(keep: KEPT_RAW))
      end
    end
  end
end
