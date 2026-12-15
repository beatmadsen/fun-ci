# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/checker_kit"

# A commit checked against the trunk the project names or has, fetched first
# when it is time to (architecture.md, Checking against the trunk).
class TestTrunkChecker < Minitest::Test
  include CheckerKit

  def test_should_find_how_the_commit_would_merge_with_the_trunk
    assert_equal MERGE.clean(ahead: 2, behind: 0), check.check.merge
  end

  def test_should_begin_no_check_when_the_project_says_none
    checker = checker(Config.new(trunk: "none", trunk_fetch: 300), FakeFetch.new)

    assert_nil checker.start("abc1234", Fetches.new(due: true))
  end

  def test_should_say_the_named_trunk_does_not_exist
    assert_equal MERGE.unknown("origin/nosuch doesn't exist; set trunk: in .fun-ci/config"),
                 check(trunk: "origin/nosuch").check.merge
  end

  def test_should_say_no_trunk_was_found
    git = FakeGit.new
    def git.refs = FunCi::Trunk::Refs.new(remotes: [], branches: ["feat/x"], heads: {})
    checker = FunCi::Trunk::Checker.new(git, Config.new(trunk: nil, trunk_fetch: 300), FakeFetch.new, -> { NOW })

    assert_equal MERGE.unknown("no trunk found; set trunk: in .fun-ci/config"),
                 checker.finish(checker.start("abc1234", Fetches.new(due: true))).check.merge
  end

  def test_should_fetch_nothing_when_no_trunk_is_found
    git = FakeGit.new
    def git.refs = FunCi::Trunk::Refs.new(remotes: [], branches: ["feat/x"], heads: {})
    checker = FunCi::Trunk::Checker.new(git, Config.new(trunk: nil, trunk_fetch: 300), FakeFetch.new, -> { NOW })

    assert_nil checker.finish(checker.start("abc1234", Fetches.new(due: true))).fetched
  end

  def test_should_name_no_tip_for_a_trunk_that_does_not_exist
    assert_nil check(trunk: "origin/nosuch").check.tip
  end

  def test_should_fetch_a_remote_trunk_when_it_is_time_to
    assert_equal FETCHED, check.fetched
  end

  def test_should_give_the_fetch_s_pid_before_it_runs
    pids = []
    checker(Config.new(trunk: nil, trunk_fetch: 300), FakeFetch.new).start("abc1234", Fetches.new(due: true)) do |pid|
      pids << pid
    end

    assert_equal [4242], pids
  end

  def test_should_not_fetch_before_the_interval_has_passed
    assert_nil check(due: false).fetched
  end

  def test_should_not_fetch_when_the_project_says_not_to
    assert_nil check(trunk_fetch: nil).fetched
  end

  def test_should_not_fetch_a_local_trunk
    assert_nil check(trunk: "develop").fetched
  end

  def test_should_check_other_heads_against_a_tip_they_were_not_checked_against
    tip = FunCi::Trunk::Tip.new(remote: "origin", branch: "main", sha: "fff0000", seen_at: NOW)
    checks = checker(Config.new(trunk: nil, trunk_fetch: 300), FakeFetch.new).recheck({ "bbb" => "old" }, tip)

    assert_equal([%w[bbb fff0000]], checks.map { |check| [check.commit, check.tip.sha] })
  end

  def test_should_leave_heads_already_checked_against_the_tip_alone
    tip = FunCi::Trunk::Tip.new(remote: "origin", branch: "main", sha: "fff0000", seen_at: NOW)

    assert_empty checker(Config.new(trunk: nil, trunk_fetch: 300), FakeFetch.new).recheck({ "ccc" => "fff0000" }, tip)
  end

  def test_should_announce_the_project_s_first_fetch
    checker = checker(Config.new(trunk: nil, trunk_fetch: 300), FakeFetch.new)

    assert_equal "fun-ci: fetching origin/main into refs/fun-ci/ now and at most every 5 minutes, touching none of " \
                 "your refs; set trunk_fetch: false in .fun-ci/config to stop.",
                 checker.notice(checker.start("abc1234", Fetches.new(due: true)) { |_pid| nil })
  end

  def test_should_announce_nothing_once_the_project_has_fetched
    checker = checker(Config.new(trunk: nil, trunk_fetch: 300), FakeFetch.new)
    fetched = Fetches.new(due: true, last: FunCi::Trunk::LastFetch.new(fetched_at: NOW, error: nil))

    assert_nil checker.notice(checker.start("abc1234", fetched) { |_pid| nil })
  end

  def test_should_announce_nothing_without_a_fetch
    checker = checker(Config.new(trunk: nil, trunk_fetch: 300), FakeFetch.new)

    assert_nil checker.notice(checker.start("abc1234", Fetches.new(due: false)))
  end

  private

  def check(trunk: nil, trunk_fetch: 300, due: true)
    checker = checker(Config.new(trunk: trunk, trunk_fetch: trunk_fetch), FakeFetch.new)
    checker.finish(checker.start("abc1234", Fetches.new(due: due)) { |_pid| nil })
  end
end
