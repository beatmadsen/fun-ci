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
    # A project's jobs are those its newest run's commit holds (`checkouts` says).
    class JobRows
      def initialize(db, checkouts)
        @db = db
        @checkouts = checkouts
      end

      # newest_commits: each project's newest run's commit, by project.
      def of(newest_commits, now:)
        rows = newest_commits.flat_map { |project, sha| rows_of(project, sha, now) }
        JobOrder.of(rows, projects: newest_commits.keys)
      end

      private

      def rows_of(project, sha, now)
        checkout = @checkouts.of(project)
        hidden = Persistence::JobVisibility.new(@db).hidden(checkout)
        Jobs::Standings.new(@db, checkout, @checkouts.jobs(project, sha), now: now).all.map do |standing|
          JobRow.new(standing: standing, hidden: hidden[standing.name])
        end
      end
    end
  end
end
