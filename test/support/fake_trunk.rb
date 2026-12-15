# frozen_string_literal: true

require_relative "trunk_kit"
require "fun_ci/trunk/checker"

# The trunk a pipeline checks its commit against, without git: every check
# finds the merge it was given, against a tip seen at `seen_at`, and fetches
# nothing.
class FakeTrunk
  include TrunkKit

  RESULT = FunCi::Trunk::Checker::Result

  # A project that checks no trunk, as with `trunk: none`.
  NONE = Object.new.tap do |none|
    def none.start(_sha, _fetches) = nil
    def none.notice(_pending) = nil
  end.freeze

  # notice: what it says of a first fetch, nil for none.
  def initialize(merge, seen_at: Time.now, notice: nil)
    @merge = merge
    @seen_at = seen_at
    @notice = notice
  end

  def start(sha, _fetches) = sha
  def notice(_pending) = @notice
  def finish(sha) = RESULT.new(check: trunk_check(sha, @merge, seen_at: @seen_at), fetched: nil)
  def release(_sha) = nil

  def recheck(heads, tip)
    heads.reject { |_, sha| sha == tip.sha }.keys.map { |commit| FunCi::Trunk::Check.new(commit: commit, tip: tip, merge: @merge) }
  end
end
