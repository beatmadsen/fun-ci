# frozen_string_literal: true

require_relative "../persistence/pipeline_run"
require_relative "../persistence/stage_job"
require_relative "../persistence/branch_visibility"
require_relative "cancelled_folding"
require_relative "row_order"
require_relative "branch_page"
require_relative "trunk_marks"

module FunCi
  module Console
    # Reads the board's branch rows: one per branch, its newest run, for the
    # branches that most need you and then those run most recently, in
    # RowOrder: a run of cancelled runs folded into one, with its stages,
    # the branch's standing against the trunk, and how the user hid the
    # branch (`hidden`, nil while in view). A hidden branch leaves its place
    # to the next one: as many more are read, and the page keeps as many in
    # view. `paging` says how many branches a page holds.
    class BranchReader
      # How many of a branch's runs are read to fold its cancelled ones and
      # find its standing against the trunk.
      BRANCH_WINDOW = 100
      RECENT_BRANCHES = Persistence::PipelineRun::BOARD_BRANCHES

      def initialize(db, paging)
        @db = db
        @paging = paging
      end

      # The rows, and whether there are branches in view beyond them, from
      # one read: the hidden branches among those read, and a page of the
      # others, the first.
      def page
        hidden = Persistence::BranchVisibility.new(@db).hidden
        in_view, out_of_view = heads_read(hidden)
        rows = (out_of_view + in_view.first(@paging.limit)).map { |head| row(head, hidden) }
        BranchPage.new(runs: RowOrder.of(rows), more: in_view.size > @paging.limit)
      end

      private

      def heads(limit, more_among: 0)
        Persistence::PipelineRun.branch_heads(@db, limit: limit, among: RECENT_BRANCHES + more_among)
      end

      # The heads in view and those hidden, of a page and one more in view.
      def heads_read(hidden)
        read = heads(@paging.limit + hidden.size + 1, more_among: hidden.size)
        read.partition { |head| !hidden.key?(branch_of(head)) }
      end

      def branch_of(head) = head.values_at(:project_path, :branch)

      def row(head, hidden)
        branch_runs = Persistence::PipelineRun.leading_to(@db, head, limit: BRANCH_WINDOW)
        folded = CancelledFolding.fold(branch_runs).first
        trunk = TrunkMarks.new(@db).mark(branch_runs).first[:trunk]
        with_stages(folded.merge(trunk: trunk, hidden: hidden[branch_of(head)]))
      end

      def with_stages(run)
        run.merge(stages: Persistence::StageJob.for_run(@db, run[:id]).map { |job| stage(job) })
      end

      def stage(job)
        { stage: job[:stage], status: job[:status], duration: Persistence::StageJob.elapsed_duration(job),
          started_at: job[:started_at], finished_order: job[:finished_order] }
      end
    end
  end
end
