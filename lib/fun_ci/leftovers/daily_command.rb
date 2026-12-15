# frozen_string_literal: true

require_relative "catalogue"
require_relative "machine"
require_relative "sweep"
require_relative "wording"
require_relative "../persistence/leftover_sweeps"

module FunCi
  module Leftovers
    # `fun-ci prune --leftovers --daily`, which a background run starts
    # (acceptance-tests.md, AT-14.19): claims the day for the machine, or
    # does nothing when another cleanup claimed it within the day; removes
    # the daily kinds, starting none past WINDOW after the claim; keeps the
    # tally; prints nothing.
    class DailyCommand
      WINDOW = 60

      # db: opened and migrated.
      def initialize(state_dir, db, clock: -> { Time.now })
        @state_dir = state_dir
        @db = db
        @clock = clock
      end

      def run
        sweeps = Persistence::LeftoverSweeps.new(@db)
        claimed = sweeps.claim(@clock.call)
        sweeps.finish(swept(claimed), at: @clock.call) if claimed
      end

      private

      def swept(claimed)
        machine = Machine.new(state_dir: @state_dir, db: @db, now: claimed)
        sweep = Sweep.new(machine, kinds: Catalogue::DAILY, deadline: claimed + WINDOW, clock: @clock)
        sweep.remove { nil }.tally(Wording.new(@state_dir))
      end
    end
  end
end
