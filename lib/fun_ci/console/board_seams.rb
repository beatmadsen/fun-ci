# frozen_string_literal: true

require_relative "checkout_lookup"
require_relative "../pipeline/run_canceller"

module FunCi
  module Console
    # What BoardData reaches beyond the database through: `run_canceller`,
    # which stops a run's or a job's processes and finds those that died;
    # `clock`, which answers the time now, deciding which jobs are due and
    # when a row was hidden; and `checkouts`, a CheckoutLookup, which says
    # each project's repository and the jobs its newest commit holds. Each left out
    # gets the real thing.
    BoardSeams = Data.define(:run_canceller, :clock, :checkouts)

    class BoardSeams
      def initialize(run_canceller: Pipeline::RunCanceller.new, clock: -> { Time.now },
                     checkouts: CheckoutLookup.new)
        super
      end
    end
  end
end
