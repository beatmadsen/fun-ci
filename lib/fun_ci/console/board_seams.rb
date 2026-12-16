# frozen_string_literal: true

require_relative "checkout_lookup"
require_relative "../pipeline/run_canceller"
require_relative "../jobs/folders"

module FunCi
  module Console
    # What BoardData reaches beyond the database through: `run_canceller`,
    # which stops a run's or a job's processes and finds those that died;
    # `clock`, which answers the time now, deciding which jobs are due and
    # when a row was hidden; and `checkouts`, a CheckoutLookup, which says
    # each project's repository; and `jobs`, which answers a project's jobs
    # when called with the project. Each left out gets the real thing.
    BoardSeams = Data.define(:run_canceller, :clock, :checkouts, :jobs)

    class BoardSeams
      def initialize(run_canceller: Pipeline::RunCanceller.new, clock: -> { Time.now },
                     checkouts: CheckoutLookup.new, jobs: ->(project) { Jobs::Folders.new(project).jobs })
        super
      end
    end
  end
end
