# frozen_string_literal: true

require_relative "../trunk/check"
require_relative "../trunk/checker"

module FunCi
  module Pipeline
    # A run's check against the trunk (architecture.md, Checking against the
    # trunk). It begins before the stages, where the database may be used
    # (claiming a fetch, recording its process, reading the other branches'
    # heads); finishes in a thread beside them, which touches no database,
    # since the slow suite's fork closes the recorder, checking the other
    # heads too when the trunk has moved; and is recorded once the stages are
    # done, through whichever recorder the run holds then. Whatever goes wrong
    # is recorded as an unknown check rather than raised into the run.
    class TrunkRun
      Result = Trunk::Checker::Result
      # What the thread found: the run's own result, and the other heads' checks.
      Found = Data.define(:result, :rechecks)

      # For a project that checks no trunk.
      class Skipped
        def finish(_recorder) = nil
        def notice = nil
      end

      # trunk: begins a check (#start(sha, fetches), nil for none), finishes it
      # (#finish(pending)), checks other heads against a tip (#recheck(heads,
      # tip)) and reaps its fetch's process once finished (#release(pending)).
      def self.start(trunk, sha, recorder)
        pending = trunk.start(sha, recorder.trunk_fetches) { |pid| recorder.trunk_fetch_process(pid) }
        pending ? begun(trunk, pending, sha, recorder) : Skipped.new
      rescue StandardError => e
        new(Thread.new { Found.new(result: failed(sha, e), rechecks: []) })
      end

      # A check whose recording fails once its fetch has begun still waits
      # for the fetch, and releases it, as any other.
      def self.begun(trunk, pending, sha, recorder)
        recorder.trunk_check_started
        heads = recorder.trunk_heads(except: sha)
        new(Thread.new { found(trunk, pending, sha, heads) }, notice: trunk.notice(pending),
                                                              release: releasing(trunk, pending))
      rescue StandardError => e
        new(Thread.new { abandoned(trunk, pending, sha, e) }, release: releasing(trunk, pending))
      end

      # The fetch's group is forgotten before its leader is reaped, so the run
      # never names a group id that is free. A trigger that dies first leaves
      # the leader to init, which reaps it, and the run names a free id: a
      # cancel signals nothing of a run whose trigger is gone, unless its slow
      # suite still holds its slot, a gap that stays. A record the database
      # refused to clear leaves the leader unreaped, its id held, until the
      # trigger exits.
      def self.releasing(trunk, pending)
        ->(recorder) { recorder.forget_trunk_fetch { trunk.release(pending) } }
      end

      def self.found(trunk, pending, sha, heads)
        rechecked(trunk, heads, Found.new(result: finished(trunk, pending, sha), rechecks: []))
      end

      def self.abandoned(trunk, pending, sha, error)
        finished(trunk, pending, sha)
        Found.new(result: failed(sha, error), rechecks: [])
      end

      def self.finished(trunk, pending, sha)
        trunk.finish(pending)
      rescue StandardError => e
        failed(sha, e)
      end

      # A recheck that goes wrong costs the other heads a fresher check, never the run its own.
      def self.rechecked(trunk, heads, found)
        tip = found.result.check&.tip
        tip ? found.with(rechecks: trunk.recheck(heads, tip)) : found
      rescue StandardError
        found
      end

      def self.failed(sha, error)
        check = Trunk::Check.new(commit: sha, tip: nil,
                                 merge: Trunk::Merge.unknown("the check failed: #{error.message}"))
        Result.new(check: check, fetched: nil)
      end
      private_class_method :begun, :releasing, :found, :abandoned, :finished, :rechecked, :failed

      attr_reader :notice

      # notice: what to tell the developer of a first fetch, or nil; release:
      # forgets and reaps the fetch's process, given the recorder.
      def initialize(thread, notice: nil, release: ->(_recorder) {})
        @thread = thread
        @notice = notice
        @release = release
      end

      def finish(recorder)
        found = @thread.value
        record(found.result, found.rechecks, recorder)
        @release.call(recorder)
      end

      private

      def record(result, rechecks, recorder)
        recorder.trunk_fetched(result.fetched, result.check&.tip) if result.fetched
        [result.check, *rechecks].compact.each { |check| recorder.trunk_checked(check) }
      end
    end
  end
end
