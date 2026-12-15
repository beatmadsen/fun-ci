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
      # per checkout, named by its path. A checkout that may be on a disk that
      # is away, or that can't be read, is never gone (Gone.path?).
      class GoneCheckouts
        # disk: the filesystem Gone.path? reads; batch: the rows to a transaction.
        def initialize(machine, disk: LocalDisk, batch: Persistence::CheckoutRows::BATCH)
          @machine = machine
          @disk = disk
          @batch = batch
        end

        def leftovers
          return [] if @machine.db.nil?

          taken = Persistence::CheckoutRows.paths(@machine.db).select { |path| takes?(path) }
          taken.map { |path| leftover(path) }
        end

        # Whether the checkout is gone, and unused for a week.
        def takes?(path) = Gone.path?(path, disk: @disk) && !rows(path).in_use?(unused_since)

        def remove(leftover)
          return :in_use unless Gone.path?(leftover.path, disk: @disk)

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
