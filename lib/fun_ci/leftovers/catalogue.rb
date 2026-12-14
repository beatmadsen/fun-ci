# frozen_string_literal: true

require_relative "finding"
require_relative "leftover"
require_relative "machine"
require_relative "kinds/stage_folders"
require_relative "kinds/branch_turns"
require_relative "kinds/dead_runs"
require_relative "kinds/slots_beyond_pool"
require_relative "kinds/gone_checkouts"
require_relative "kinds/stray_outputs"

module FunCi
  module Leftovers
    # Every kind of leftover fun-ci knows, in the order they are walked
    # (architecture.md, State and its lifetimes): each a class named in the
    # inventory there, made with a Machine, whose #leftovers lists its own.
    module Catalogue
      KINDS = [
        Kinds::StageFolders,
        Kinds::DeadRuns,
        Kinds::BranchTurns,
        Kinds::SlotsBeyondPool,
        Kinds::GoneCheckouts,
        Kinds::StrayOutputs
      ].freeze

      # The leftovers every kind lists, and the failure of each kind whose
      # listing raised. A path one kind lists is not listed again by a later one.
      def self.finding(machine, kinds: KINDS)
        found = kinds.map { |kind| Finding.of(kind, machine) }.reduce(Finding::NONE, :+)
        Finding.new(leftovers: found.leftovers.uniq(&:path), failures: found.failures)
      end
    end
  end
end
