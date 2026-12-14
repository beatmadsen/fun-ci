# frozen_string_literal: true

require_relative "../leftover"
require_relative "../gone"
require_relative "../size"
require_relative "../../persistence/checkout_rows"

module FunCi
  module Leftovers
    module Kinds
      # The rows of a checkout that is gone and unused for a week
      # (acceptance-tests.md, AT-14.15), with their raw output: one leftover
      # per checkout, named by its path. A checkout under a mount root may
      # only be on a disk that is away, so it is never gone (Gone.path?).
      class GoneCheckouts
        # exist: whether a path exists; batch: the rows to a transaction.
        def initialize(machine, exist: File.method(:exist?), batch: Persistence::CheckoutRows::BATCH)
          @machine = machine
          @exist = exist
          @batch = batch
        end

        def leftovers
          return [] if @machine.db.nil?

          gone = Persistence::CheckoutRows.paths(@machine.db).select { |path| Gone.path?(path, exist: @exist) }
          unused = gone.reject { |path| rows(path).in_use?(unused_since) }
          unused.map { |path| leftover(path) }
        end

        def remove(leftover)
          return :in_use unless Gone.path?(leftover.path, exist: @exist)

          rows(leftover.path).delete(older_than: unused_since)
        end

        private

        def rows(path) = Persistence::CheckoutRows.new(@machine.db, path, batch: @batch)
        def unused_since = @machine.now - Gone::WEEK

        def leftover(path)
          checkout = rows(path)
          bytes = checkout.raw_paths.sum { |file| Size.of(file) }
          Leftover.new(kind: self, path: path, reason: reason(checkout), bytes: bytes)
        end

        def reason(checkout)
          newest = checkout.newest
          since = newest ? " since #{newest.utc.strftime("%Y-%m-%d")}" : ""
          "gone#{since}: #{counts(checkout.counts)}"
        end

        def counts(counted)
          counted.map { |label, rows| "#{format_number(rows)} #{label}#{"s" unless rows == 1}" }.join(", ")
        end

        def format_number(number) = number.to_s.reverse.scan(/\d{1,3}/).join(",").reverse
      end
    end
  end
end
