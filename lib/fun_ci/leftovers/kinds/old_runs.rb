# frozen_string_literal: true

require_relative "../leftover"
require_relative "../counts"
require_relative "../size"
require_relative "gone_checkouts"
require_relative "../../persistence/old_runs"
require_relative "../../persistence/retention"

module FunCi
  module Leftovers
    module Kinds
      # The runs of a checkout beyond its newest 1,000 and what hangs on them,
      # and the evidence and raw output kept past what retention allows
      # (acceptance-tests.md, AT-14.17), for each checkout the cleanup does not
      # take whole (GoneCheckouts). One leftover per checkout, named
      # `<checkout>: old runs`.
      class OldRuns
        Retention = Persistence::Retention
        KEEP = 1000
        SUFFIX = ": old runs"

        # keep: the final runs a checkout keeps; exist: whether a path exists.
        def initialize(machine, keep: KEEP, exist: File.method(:exist?), batch: Persistence::OldRuns::BATCH)
          @machine = machine
          @keep = keep
          @gone = GoneCheckouts.new(machine, exist: exist)
          @batch = batch
        end

        def leftovers
          return [] if @machine.db.nil?

          paths = Persistence::CheckoutRows.paths(@machine.db).reject { |path| @gone.takes?(path) }
          paths.filter_map { |path| leftover(path) }
        end

        def remove(leftover)
          path = leftover.path.delete_suffix(SUFFIX)
          old_runs(path).delete
          Retention.apply(@machine.db, path)
          :removed
        end

        private

        def old_runs(path) = Persistence::OldRuns.new(@machine.db, path, keep: @keep, batch: @batch)

        def leftover(path)
          old = old_runs(path)
          backlog = Retention.backlog(@machine.db, path)
          phrases = phrases(old.counts, backlog)
          return if phrases.empty?

          bytes = (old.raw_paths + backlog.raw_paths).uniq.sum { |file| Size.of(file) }
          Leftover.new(kind: self, path: "#{path}#{SUFFIX}", reason: phrases.join(", "), bytes: bytes)
        end

        def phrases(counted, backlog)
          [(Counts.words(counted) unless counted.empty?), evidence_phrase(backlog), raw_phrase(backlog)].compact
        end

        def evidence_phrase(backlog)
          stages = backlog.evidence_stages
          "evidence of #{Counts.noun(stages, "stage")} past the newest #{Retention::KEPT_RUNS} runs" if stages.positive?
        end

        def raw_phrase(backlog)
          stages = backlog.raw_paths.size
          return unless stages.positive?

          "raw output of #{Counts.noun(stages, "stage")} past the newest #{Retention::KEPT_RAW} runs"
        end
      end
    end
  end
end
