# frozen_string_literal: true

require_relative "pipeline_run"
require_relative "trunk_checks"
require_relative "trunk_fetches"

module FunCi
  module Persistence
    # What a run records about the trunk (architecture.md, Checking against the trunk), under the
    # run's project. Expects @db and @pipeline_run_id, and #tolerating.
    module TrunkRecording
      # A fetch that never happens, for a run whose project can't be read.
      class NoFetches
        def claim(now:, **) = now
        def last = nil
      end

      def trunk_check_started
        tolerating { PipelineRun.trunk_started(@db, @pipeline_run_id, Time.now) }
      end

      def trunk_fetches = tolerating { TrunkFetches.new(@db, project) } || NoFetches.new

      # The fetch's process group, which cancelling the run kills.
      def trunk_fetch_process(pgid)
        tolerating { @db.execute("UPDATE pipeline_runs SET fetch_pgid = ? WHERE id = ?", [pgid, @pipeline_run_id]) }
      end

      # Forgets the fetch's process group once the fetch has ended, then
      # yields, unless the database refused the write and the run still names it.
      def forget_trunk_fetch
        forgotten = tolerating { PipelineRun.forget_fetch(@db, @pipeline_run_id) }
        yield if forgotten
      end

      # How the fetch went; a tip it fetched counts as seen now in every check against it.
      def trunk_fetched(fetched, tip)
        tolerating do
          TrunkFetches.new(@db, project).finished(fetched, at: Time.now)
          TrunkChecks.new(@db, project).seen(tip.sha, at: Time.now) if tip && !fetched.error
        end
      end

      # { commit => trunk SHA } for the other branches' newest checked runs.
      def trunk_heads(except:) = tolerating { TrunkChecks.new(@db, project).branch_heads(except: except) } || {}

      def trunk_checked(check)
        tolerating { TrunkChecks.new(@db, project).record(check, checked_at: Time.now) }
      end

      private

      def project = PipelineRun.find(@db, @pipeline_run_id)[:project_path]
    end
  end
end
