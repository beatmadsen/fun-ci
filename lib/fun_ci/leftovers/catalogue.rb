# frozen_string_literal: true

require_relative "leftover"
require_relative "machine"
require_relative "kinds/stage_folders"
require_relative "kinds/branch_turns"
require_relative "kinds/slots_beyond_pool"

module FunCi
  module Leftovers
    # Every kind of leftover fun-ci knows, in the order they are walked
    # (architecture.md, State and its lifetimes): each a class named in the
    # inventory there, made with a Machine, whose #leftovers lists its own.
    module Catalogue
      KINDS = [Kinds::StageFolders, Kinds::BranchTurns, Kinds::SlotsBeyondPool].freeze

      # A path one kind lists is not listed again by a later one.
      def self.leftovers(machine, kinds: KINDS)
        kinds.flat_map { |kind| kind.new(machine).leftovers }.uniq(&:path)
      end
    end
  end
end
