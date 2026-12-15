# frozen_string_literal: true

require_relative "fake_trunk"
require "fun_ci/pipeline/trunk_run"

# Trunks and a recorder for tests of Pipeline::TrunkRun, without git or a database.
module TrunkRunKit
  CLEAN = FunCi::Trunk::Merge.clean(ahead: 1, behind: 2)
  RESULT = FunCi::Trunk::Checker::Result
  FETCHED = FunCi::Trunk::Fetched.new(error: nil)

  # Fetches a trunk as pid 4242, and finds it clean; keeps in `events` what was done to the fetch.
  class FetchingTrunk
    include TrunkKit

    attr_reader :events

    def initialize(events = [])
      @events = events
    end

    def start(sha, _fetches)
      yield 4242
      sha
    end

    def finish(sha)
      @events << [:finished, sha]
      RESULT.new(check: trunk_check(sha, CLEAN, seen_at: Time.now), fetched: FETCHED)
    end

    def release(sha) = @events << [:released, sha]
    def notice(pending) = "fun-ci: fetching for #{pending}"

    def recheck(heads, tip)
      heads.keys.map { |commit| FunCi::Trunk::Check.new(commit: commit, tip: tip, merge: CLEAN) }
    end
  end

  # A trunk whose check raises in the thread.
  class RaisingTrunk
    def start(sha, _fetches) = sha
    def notice(_pending) = nil
    def finish(_sha) = raise(IOError, "git went away")
    def release(_sha) = nil
  end

  # A trunk that can't even begin its check.
  class BrokenTrunk
    def start(_sha, _fetches) = raise(IOError, "no git")
  end

  # Remembers what the run recorded about the trunk.
  class TrunkRecorder
    attr_reader :calls

    def initialize = @calls = []
    def trunk_fetches = :fetches
    def trunk_heads(except:) = except && { "bbb2222" => "old" }
    def trunk_check_started = @calls << [:started]
    def trunk_fetch_process(pid) = @calls << [:process, pid]

    def forget_trunk_fetch
      @calls << [:forgotten]
      yield
    end

    def trunk_fetched(fetched, tip) = @calls << [:fetched, fetched, tip&.sha]
    def trunk_checked(check) = @calls << [:checked, check.merge, check.commit]
  end

  private

  def run_with(trunk)
    recorder = TrunkRecorder.new
    FunCi::Pipeline::TrunkRun.start(trunk, "abc1234", recorder).finish(recorder)
    recorder
  end
end
