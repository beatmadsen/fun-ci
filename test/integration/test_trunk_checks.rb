# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/trunk_kit"
require "fun_ci/persistence/database"
require "fun_ci/persistence/trunk_checks"
require "fun_ci/persistence/pipeline_run"

# Checks of a project's commits against its trunk, written once per commit and trunk SHA, of which a
# commit keeps its latest alone.
class TestTrunkChecks < Minitest::Test
  include DatabaseTestSetup
  include TrunkKit

  SEEN = Time.utc(2026, 9, 29, 10, 0, 0)
  CONFLICTS = MERGE.conflicts(["lib/cart.rb"], ahead: 3, behind: 4)

  def setup
    setup_test_db
    @checks = FunCi::Persistence::TrunkChecks.new(@db, "/project")
  end

  def teardown = teardown_test_db

  def record_run(sha, branch)
    FunCi::Persistence::PipelineRun.create(@db, commit_hash: sha, branch: branch, project_path: "/project")
  end

  def check_count(sha, project: "/project")
    @db.get_first_value("SELECT COUNT(*) FROM trunk_checks WHERE project_path = ? AND commit_hash = ?", [project, sha])
  end

  def test_should_give_back_the_recorded_check_as_the_commit_s_latest
    @checks.record(trunk_check("abc1234", CONFLICTS, seen_at: SEEN), checked_at: SEEN)

    assert_equal trunk_check("abc1234", CONFLICTS, seen_at: SEEN).with(checked_at: SEEN), @checks.latest("abc1234")
  end

  def test_should_say_when_the_latest_check_was_recorded
    @checks.record(trunk_check("abc1234", CONFLICTS, seen_at: SEEN), checked_at: SEEN + 30)

    assert_equal SEEN + 30, @checks.latest("abc1234").checked_at
  end

  def test_should_take_the_check_against_the_trunk_seen_last_as_the_latest
    @checks.record(trunk_check("abc1234", CONFLICTS, seen_at: SEEN + 60, sha: "bbb"), checked_at: SEEN)
    @checks.record(trunk_check("abc1234", CONFLICTS, seen_at: SEEN, sha: "aaa"), checked_at: SEEN)

    assert_equal "bbb", @checks.latest("abc1234").tip.sha
  end

  def test_should_leave_a_commit_one_row_when_it_is_checked_against_a_new_tip
    @checks.record(trunk_check("abc1234", CONFLICTS, seen_at: SEEN, sha: "aaa"), checked_at: SEEN)
    @checks.record(trunk_check("abc1234", CONFLICTS, seen_at: SEEN + 60, sha: "bbb"), checked_at: SEEN + 60)

    assert_equal [1, "bbb"], [check_count("abc1234"), @checks.latest("abc1234").tip.sha]
  end

  def test_should_keep_the_latest_check_when_a_lower_ranked_one_is_recorded_afterwards
    @checks.record(trunk_check("abc1234", CONFLICTS, seen_at: SEEN + 60, sha: "bbb"), checked_at: SEEN + 60)
    @checks.record(trunk_check("abc1234", CONFLICTS, seen_at: SEEN, sha: "aaa"), checked_at: SEEN + 120)

    assert_equal [1, "bbb"], [check_count("abc1234"), @checks.latest("abc1234").tip.sha]
  end

  def test_should_keep_another_commit_s_check_when_a_commit_is_checked_again
    @checks.record(trunk_check("other12", CONFLICTS, seen_at: SEEN, sha: "aaa"), checked_at: SEEN)
    @checks.record(trunk_check("abc1234", CONFLICTS, seen_at: SEEN, sha: "aaa"), checked_at: SEEN)
    @checks.record(trunk_check("abc1234", CONFLICTS, seen_at: SEEN + 60, sha: "bbb"), checked_at: SEEN + 60)

    assert_equal 1, check_count("other12")
  end

  def test_should_keep_another_project_s_check_when_a_commit_is_checked_again
    FunCi::Persistence::TrunkChecks.new(@db, "/elsewhere").record(trunk_check("abc1234", CONFLICTS, seen_at: SEEN),
                                                                  checked_at: SEEN)
    @checks.record(trunk_check("abc1234", CONFLICTS, seen_at: SEEN + 60, sha: "bbb"), checked_at: SEEN + 60)
    @checks.record(trunk_check("abc1234", CONFLICTS, seen_at: SEEN + 120, sha: "ccc"), checked_at: SEEN + 120)

    assert_equal 1, check_count("abc1234", project: "/elsewhere")
  end

  def test_should_keep_the_first_check_of_a_pair_recorded_twice
    @checks.record(trunk_check("abc1234", MERGE.clean(ahead: 3, behind: 4), seen_at: SEEN), checked_at: SEEN)
    @checks.record(trunk_check("abc1234", CONFLICTS, seen_at: SEEN), checked_at: SEEN)

    assert_equal "clean", @checks.latest("abc1234").merge.outcome
  end

  def test_should_count_checks_against_a_tip_fetched_again_as_seen_then
    @checks.record(trunk_check("abc1234", CONFLICTS, seen_at: SEEN, sha: "fff"), checked_at: SEEN)
    @checks.seen("fff", at: SEEN + 600)

    assert_equal SEEN + 600, @checks.latest("abc1234").tip.seen_at
  end

  def test_should_leave_checks_against_another_tip_as_they_were_seen
    @checks.record(trunk_check("abc1234", CONFLICTS, seen_at: SEEN, sha: "aaa"), checked_at: SEEN)
    @checks.seen("fff", at: SEEN + 600)

    assert_equal SEEN, @checks.latest("abc1234").tip.seen_at
  end

  def test_should_name_each_branch_s_newest_checked_commit_and_the_tip_it_was_checked_against
    record_run("aaa", "main")
    record_run("bbb", "feat/x")
    @checks.record(trunk_check("bbb", CONFLICTS, seen_at: SEEN, sha: "fff"), checked_at: SEEN)

    assert_equal({ "bbb" => "fff" }, @checks.branch_heads(except: "zzz"))
  end

  def test_should_leave_out_a_branch_s_older_runs
    record_run("bbb", "feat/x")
    @checks.record(trunk_check("bbb", CONFLICTS, seen_at: SEEN, sha: "fff"), checked_at: SEEN)
    record_run("ccc", "feat/x")

    assert_empty @checks.branch_heads(except: "zzz")
  end

  # A commit run again keeps its place (acceptance-tests.md, AT-9.20).
  def test_should_leave_out_an_older_commit_run_again
    record_run("bbb", "feat/x")
    @checks.record(trunk_check("bbb", CONFLICTS, seen_at: SEEN, sha: "fff"), checked_at: SEEN)
    record_run("ccc", "feat/x")
    record_run("bbb", "feat/x")

    assert_empty @checks.branch_heads(except: "zzz")
  end

  def test_should_leave_out_the_commit_the_run_checks_itself
    record_run("bbb", "feat/x")
    @checks.record(trunk_check("bbb", CONFLICTS, seen_at: SEEN, sha: "fff"), checked_at: SEEN)

    assert_empty @checks.branch_heads(except: "bbb")
  end

  def test_should_not_find_another_project_s_check_of_the_same_commit
    FunCi::Persistence::TrunkChecks.new(@db, "/elsewhere").record(trunk_check("abc1234", CONFLICTS, seen_at: SEEN),
                                                                  checked_at: SEEN)

    assert_nil @checks.latest("abc1234")
  end
end
