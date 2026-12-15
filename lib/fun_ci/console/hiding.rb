# frozen_string_literal: true

require_relative "../persistence/job_visibility"
require_relative "../persistence/branch_visibility"

module FunCi
  module Console
    # What the console does to keep a job or a branch out of view, and to
    # show it again. `clock` answers the time now, from which a row is hidden.
    class Hiding
      def initialize(db, clock)
        @db = db
        @clock = clock
      end

      # Keeps the job of `row` (a JobRow) out of view from now: `snoozed`, until it runs again, or `ignored`.
      def hide_job(row, kind)
        Persistence::JobVisibility.new(@db).hide(row.project, row.name, kind, at: @clock.call)
      end

      def show_job(row) = Persistence::JobVisibility.new(@db).show(row.project, row.name)

      # Keeps the branch of the run `row` out of view from now: `snoozed`, until its next run, or `ignored`.
      def hide_run(row, kind)
        Persistence::BranchVisibility.new(@db).hide(row[:project_path], row[:branch], kind, at: @clock.call)
      end

      def show_run(row) = Persistence::BranchVisibility.new(@db).show(row[:project_path], row[:branch])
    end
  end
end
