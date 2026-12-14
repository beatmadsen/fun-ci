# frozen_string_literal: true

require_relative "../leftover"
require_relative "../gone"
require_relative "../counts"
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

          taken = Persistence::CheckoutRows.paths(@machine.db).select { |path| takes?(path) }
          taken.map { |path| leftover(path) }
        end

        # Whether the checkout is gone, and unused for a week.
        def takes?(path) = Gone.path?(path, exist: @exist) && !rows(path).in_use?(unused_since)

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
          "gone#{since}: #{Counts.words(checkout.counts)}"
        end
      end
    end
  end
end
