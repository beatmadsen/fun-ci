# frozen_string_literal: true

require "time"
require_relative "../persistence/pipeline_run"
require_relative "../persistence/active_runs"
require_relative "streak_counter"
require_relative "trunk_marks"
require_relative "branch_reader"
require_relative "hiding"
require_relative "paging"
require_relative "job_rows"
require_relative "board_seams"
require_relative "../persistence/active_jobs"

module FunCi
  module Console
    class BoardData
      # seams: a BoardSeams.
      def initialize(db, page_size: 15, seams: BoardSeams.new)
        @db = db
        @paging = Paging.new(page_size)
        @seams = seams
      end

      def load_more = @paging.load_more

      # Pages by `page_size` from now on, loading at least one such page.
      def resize(page_size) = @paging.resize(page_size)

      # Records failed each slow suite whose process died (acceptance-tests.md, AT-8.3).
      def record_dead_slow_suites = @seams.run_canceller.record_dead(@db)

      # The job section's rows (JobRows): the jobs the newest run of each
      # project among `runs` holds, those the user hid among them, marked.
      def jobs(runs) = JobRows.new(@db, @seams.checkouts).of(newest_commits(runs), now: @seams.clock.call)

      # Keeps the job of `row` (a JobRow) out of view from now: `snoozed`, until it runs again, or `ignored`.
      def hide_job(row, kind) = hiding.hide_job(row, kind)

      def show_job(row) = hiding.show_job(row)

      # Keeps the branch of the run `row` out of view from now: `snoozed`, until its next run, or `ignored`.
      def hide_run(row, kind) = hiding.hide_run(row, kind)

      def show_run(row) = hiding.show_run(row)

      # Records failed each job whose process died (acceptance-tests.md, AT-13.6).
      def record_dead_jobs = @seams.run_canceller.record_dead_jobs(@db)

      # Stops a daily or weekly job's processes, then records it cancelled,
      # unless it has finished meanwhile.
      def cancel_job(id) = @seams.run_canceller.cancel_job(@db, id)

      # One row per branch, its newest run (BranchReader): the rows of the
      # branches in view, a page of them.
      def runs = branch_page.runs

      # The rows `runs` says, and whether there are branches in view beyond them.
      def branch_page = BranchReader.new(@db, @paging).page

      # The projects among `runs` whose trunk is stale.
      def stale_trunks(runs, now:) = TrunkMarks.new(@db).stale(runs, now: now)

      def streak
        pipeline_runs = Persistence::PipelineRun.recent(@db, limit: @paging.limit)
        StreakCounter.count(pipeline_runs)
      end

      # Stops the run's processes, then records it cancelled. A run that has
      # finished meanwhile is left as it is.
      def cancel_run(run_id)
        Persistence::ActiveRuns.with_id(@db, run_id).each { |run| @seams.run_canceller.cancel(@db, run) }
      end

      private

      def newest_commits(runs)
        by_project = runs.select { |run| run[:project_path] }.group_by { |run| run[:project_path] }
        by_project.transform_values { |project_runs| project_runs.max_by { |run| run[:id] }[:commit_hash] }
      end

      def hiding = Hiding.new(@db, @seams.clock)
    end
  end
end
