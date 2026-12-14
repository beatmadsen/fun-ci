# frozen_string_literal: true

module FunCi
  module Persistence
    # Which job runs are a checkout's (a Jobs::Checkout's), on `job_runs` named
    # `run`: those of its repository, whichever checkout claimed them, so a job
    # runs once a period per repository (acceptance-tests.md, AT-14.22); and
    # those kept before runs named their repository, by the checkout's path.
    module JobRunScope
      CONDITION = "(run.repository = ? OR (run.repository IS NULL AND run.project_path = ?))"

      # CONDITION's parameters, in its order.
      def self.params(checkout) = [checkout.repository, checkout.project]
    end
  end
end
