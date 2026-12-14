# frozen_string_literal: true

module FunCi
  module Leftovers
    # A leftover and its kind's answer to removing it: :removed, :in_use, or
    # the error the removal raised.
    Removal = Data.define(:leftover, :answer)

    # Methods reopened rather than in Data.define's block, which mutineer
    # would attribute to the module.
    class Removal
      def self.of(leftover)
        new(leftover: leftover, answer: leftover.kind.remove(leftover))
      rescue StandardError => e
        new(leftover: leftover, answer: e)
      end

      def removed? = answer == :removed
      def in_use? = answer == :in_use
      def failed? = !removed? && !in_use?

      # The line `fun-ci prune --leftovers` prints for it: the dry run's line
      # once it is removed.
      def line(wording)
        return wording.leftover(leftover) if removed?
        return "Skipped, in use: #{wording.place(leftover.path)}" if in_use?

        "Couldn't remove #{wording.place(leftover.path)}: #{answer.message}"
      end
    end
  end
end
