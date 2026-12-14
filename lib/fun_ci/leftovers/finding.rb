# frozen_string_literal: true

module FunCi
  module Leftovers
    # A kind of leftover whose listing raised, and the error: the others are
    # listed all the same (acceptance-tests.md, AT-14.9).
    ListingFailure = Data.define(:kind, :error)

    # The leftovers some kinds listed, and the failures of those whose listing
    # raised.
    Finding = Data.define(:leftovers, :failures)

    # Methods reopened rather than in Data.define's block, which mutineer
    # would attribute to the module.
    class ListingFailure
      def removed? = false
      def in_use? = false
      def failed? = true
      def line(_wording) = "Couldn't list the leftovers of kind #{kind.name.split("::").last}: #{error.message}"
    end

    class Finding
      NONE = Finding.new(leftovers: [], failures: [])

      # The leftovers `kind` lists on `machine`, or its failure.
      def self.of(kind, machine)
        new(leftovers: kind.new(machine).leftovers, failures: [])
      rescue StandardError => e
        new(leftovers: [], failures: [ListingFailure.new(kind: kind, error: e)])
      end

      def +(other) = Finding.new(leftovers: leftovers + other.leftovers, failures: failures + other.failures)
    end
  end
end
