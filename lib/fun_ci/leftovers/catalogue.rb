# frozen_string_literal: true

require_relative "finding"
require_relative "leftover"
require_relative "machine"
require_relative "kinds/stage_folders"
require_relative "kinds/dead_runs"
require_relative "kinds/gone_repositories"
require_relative "kinds/bare_folders"
require_relative "kinds/branch_turns"
require_relative "kinds/slots_beyond_pool"
require_relative "kinds/gone_jobs"
require_relative "kinds/legacy_folders"
require_relative "kinds/gone_checkouts"
require_relative "kinds/old_runs"
require_relative "kinds/stray_outputs"
require_relative "kinds/free_pages"

module FunCi
  module Leftovers
    # Every kind of leftover fun-ci knows, in the order they are walked
    # (architecture.md, State and its lifetimes): each a class named in the
    # inventory there, made with a Machine, whose #leftovers lists its own.
    module Catalogue
      # Whole folders before the entries inside folders.
      KINDS = [
        Kinds::StageFolders,
        Kinds::DeadRuns,
        Kinds::GoneRepositories,
        Kinds::BareFolders,
        Kinds::BranchTurns,
        Kinds::SlotsBeyondPool,
        Kinds::GoneJobs,
        Kinds::LegacyFolders,
        Kinds::GoneCheckouts,
        Kinds::OldRuns,
        Kinds::StrayOutputs,
        Kinds::FreePages
      ].freeze

      # The kinds the daily cleanup takes: not the free pages, since a VACUUM
      # holds the database for its whole length, and SQLite reuses free pages.
      DAILY = (KINDS - [Kinds::FreePages]).freeze

      # The leftovers every kind lists, and the failure of each kind whose
      # listing raised.
      def self.finding(machine, kinds: KINDS)
        found = kinds.map { |kind| Finding.of(kind, machine) }.reduce(Finding::NONE, :+)
        Finding.new(leftovers: outermost(found.leftovers), failures: found.failures)
      end

      # The leftovers, in the kinds' order, without those at or under a path
      # an earlier one lists, so no byte counts twice.
      def self.outermost(leftovers)
        leftovers.each_with_object([]) { |leftover, kept| kept << leftover unless covered?(leftover.path, kept) }
      end

      def self.covered?(path, kept) = kept.any? { |earlier| inside?(path, earlier.path) }
      def self.inside?(path, folder) = path == folder || path.start_with?("#{folder}/")
      private_class_method :outermost, :covered?, :inside?
    end
  end
end
