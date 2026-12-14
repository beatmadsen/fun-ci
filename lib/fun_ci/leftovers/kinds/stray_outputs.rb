# frozen_string_literal: true

require_relative "../leftover"
require_relative "../size"
require_relative "../../persistence/raw_outputs"

module FunCi
  module Leftovers
    module Kinds
      # A raw output file whose stage row or job run is gone (acceptance-tests.md,
      # AT-14.16): `raw/<id>.gz` is a stage's, `raw-jobs/<id>.gz` a job run's.
      # A kill between deleting a row and its file leaves one.
      class StrayOutputs
        # The folder of a kind of file, the table whose ids name them and what each is of.
        Source = Data.define(:folder, :table, :of)
        SOURCES = [Source.new("raw", "stage_jobs", "a stage"), Source.new("raw-jobs", "job_runs", "a job run")].freeze

        def initialize(machine)
          @machine = machine
        end

        def leftovers
          return [] if @machine.db.nil?

          SOURCES.flat_map { |source| strays(source).map { |file| leftover(file, source) } }
        end

        def remove(leftover)
          source = SOURCES.find { |candidate| candidate.folder == File.basename(File.dirname(leftover.path)) }
          return :in_use if row?(source.table, File.basename(leftover.path, ".gz"))

          FileUtils.rm_f(leftover.path)
          :removed
        end

        private

        def strays(source)
          ids = @machine.db.execute("SELECT id FROM #{source.table}").flatten
          Persistence::RawOutputs.new(File.join(File.dirname(@machine.db.filename("main")), source.folder)).strays(ids)
        end

        def row?(table, id) = !@machine.db.get_first_value("SELECT 1 FROM #{table} WHERE id = ?", [id]).nil?

        def leftover(file, source)
          reason = "raw output of #{source.of} whose row is gone"
          Leftover.new(kind: self, path: file, reason: reason, bytes: Size.of(file))
        end
      end
    end
  end
end
