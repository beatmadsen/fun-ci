# frozen_string_literal: true

require "fun_ci/trunk/checker"

# A repository, fetches and a fetcher for tests of Trunk::Checker, without git.
module CheckerKit
  MERGE = FunCi::Trunk::Merge
  ANSWER = FunCi::Trunk::MergeCheck::Answer
  NOW = Time.utc(2026, 9, 29, 10)
  Config = Data.define(:trunk, :trunk_fetch)
  FETCHED = FunCi::Trunk::Fetched.new(error: nil)

  # A repository whose origin/main is at fff0000 in both refs; the commit is two ahead of it.
  class FakeGit
    def refs = FunCi::Trunk::Refs.new(remotes: ["origin"], branches: %w[origin/main develop], heads: {})

    def rev(ref)
      %w[refs/remotes/origin/main refs/fun-ci/trunk/origin/main refs/heads/develop].include?(ref) && "fff0000"
    end

    def moved_at(_ref) = NOW
    def counts(_commit, _trunk) = ANSWER.new(status: 0, out: "2\t0\n", err: "")
  end

  # Starts a fetch as pid 4242 and finds it fetched.
  class FakeFetch
    attr_reader :started, :released

    def start(ref)
      @started = ref
      yield 4242
      :started
    end

    def finish(_started, deadline:) = deadline && FETCHED
    def release(started) = @released = started
  end

  # Fetches whose interval allows one or not.
  Fetches = Data.define(:due, :last) do
    def initialize(last: nil, **) = super
    def claim(now:, interval:) = interval && due && now
  end

  private

  def checker(config, fetch) = FunCi::Trunk::Checker.new(FakeGit.new, config, fetch, -> { NOW })
end
