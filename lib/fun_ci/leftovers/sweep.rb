# frozen_string_literal: true

require_relative "catalogue"
require_relative "finding"
require_relative "removal"
require_relative "../persistence/leftover_sweeps"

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

      class Outcome
        # The bytes removed, and the count of errors and the first one's line,
        # as Wording says it.
        def tally(wording)
          Persistence::LeftoverSweeps::Tally.new(removed: removed.sum(&:bytes), errors: errors.size,
                                                 error: errors.first&.line(wording))
        end
      end

      # No listing and no removal starts past the deadline, by the clock; one
      # that has started runs to its end.
      def initialize(machine, kinds: Catalogue::KINDS, deadline: nil, clock: -> { Time.now })
        @machine = machine
        @kinds = kinds
        @deadline = deadline
        @clock = clock
      end

      # Yields each step (a Removal or a ListingFailure) as it happens, and
      # answers the Outcome.
      def remove(&tell)
        steps = @kinds.flat_map { |kind| removals(kind, &tell) }
        Outcome.new(removed: leftovers(steps, :removed?), in_use: leftovers(steps, :in_use?),
                    errors: steps.select(&:failed?))
      end

      private

      def removals(kind, &)
        return [] if late?

        finding = Finding.of(kind, @machine)
        steps = finding.failures.each(&)
        steps + started(finding.leftovers, &)
      end

      # The removals of the leftovers, each started only while it isn't late.
      def started(leftovers, &tell)
        in_time = leftovers.lazy.take_while { !late? }
        in_time.map { |leftover| Removal.of(leftover).tap(&tell) }.to_a
      end

      def late? = !@deadline.nil? && @clock.call > @deadline

      def leftovers(steps, answer) = steps.select(&answer).map(&:leftover)
    end
  end
end
