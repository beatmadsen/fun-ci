# frozen_string_literal: true

require_relative "catalogue"
require_relative "finding"
require_relative "removal"

module FunCi
  module Leftovers
    # Removes the machine's leftovers kind by kind, in the catalogue's order
    # (architecture.md, The leftovers are a catalogue of kinds): each kind
    # lists its own once the kinds before it removed theirs. A leftover in use
    # is skipped, and an error is kept while the others go on.
    class Sweep
      # The leftovers removed and those in use, and the failed steps
      # (Removal, ListingFailure).
      Outcome = Data.define(:removed, :in_use, :errors)

      def initialize(machine, kinds: Catalogue::KINDS)
        @machine = machine
        @kinds = kinds
      end

      # Yields each step (a Removal or a ListingFailure) as it happens, and
      # answers the Outcome.
      def remove(&tell)
        steps = @kinds.flat_map { |kind| removals(kind, &tell) }
        Outcome.new(removed: leftovers(steps, :removed?), in_use: leftovers(steps, :in_use?),
                    errors: steps.select(&:failed?))
      end

      private

      def removals(kind, &tell)
        finding = Finding.of(kind, @machine)
        steps = finding.failures.each(&tell)
        steps + finding.leftovers.map { |leftover| Removal.of(leftover).tap(&tell) }
      end

      def leftovers(steps, answer) = steps.select(&answer).map(&:leftover)
    end
  end
end
