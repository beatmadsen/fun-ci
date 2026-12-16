# frozen_string_literal: true

require_relative "job_order"
require_relative "job_row"
require_relative "../jobs/standings"
require_relative "../persistence/job_visibility"

module FunCi
  module Console
    # The job section's rows (design.md, The console): where each daily and
    # weekly job of the board's projects stands (Jobs::Standing), by the
    # latest run of its repository, which `checkouts` (a CheckoutLookup) says,
    # and how the user hid it, if they did (Persistence::JobVisibility), in JobOrder.
    class JobRows
      # jobs: answers a project's jobs (Jobs::Job) when called with the project.
      def initialize(db, checkouts, jobs)
        @db = db
        @checkouts = checkouts
        @jobs = jobs
      end

      def of(projects, now:)
        JobOrder.of(projects.flat_map { |project| rows_of(project, now) }, projects: projects)
      end

      private

      def rows_of(project, now)
        checkout = @checkouts.of(project)
        hidden = Persistence::JobVisibility.new(@db).hidden(checkout)
        Jobs::Standings.new(@db, checkout, @jobs.call(project), now: now).all.map do |standing|
          JobRow.new(standing: standing, hidden: hidden[standing.name])
        end
      end
    end
  end
end
