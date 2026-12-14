# frozen_string_literal: true

module FunCi
  module Leftovers
    # How a leftover's reason counts rows: `4,812 runs, 1 job run`.
    module Counts
      # { "run" => 4812, "job run" => 1 }: each count with its label, in the plural unless it is 1.
      def self.words(counted)
        counted.map { |label, rows| noun(rows, label) }.join(", ")
      end

      def self.noun(rows, label) = "#{thousands(rows)} #{label}#{"s" unless rows == 1}"

      def self.thousands(number) = number.to_s.reverse.scan(/\d{1,3}/).join(",").reverse
    end
  end
end
