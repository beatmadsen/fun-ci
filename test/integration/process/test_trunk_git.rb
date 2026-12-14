# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/imported_repo"
require "fun_ci/trunk/git"

# The git the trunk check asks, against real repositories. Counting the
# commits each side lacks, and rev, are read on a real clone in
# TestTrunkLocal and TestTrunkCheckerOnRealGit.
class TestTrunkGit < Minitest::Test
  SEEDED_AT = 1_700_000_000
  TRUNK_MOVED_AT = 1_700_000_500
  OWN_TRUNK_MADE_AT = 1_700_000_300
  TRUNK = "refs/remotes/origin/main"
  WORK = "refs/heads/feat/cart"

  def setup = @repo = ImportedRepo.create
  def teardown = @repo.remove

  def test_should_list_the_remotes_branches_and_default_branches
    conflicting
    @repo.git("remote", "add", "origin", File.join(@repo.dir, "remote.git"))
    @repo.git("symbolic-ref", "refs/remotes/origin/HEAD", TRUNK)

    assert_equal FunCi::Trunk::Refs.new(remotes: ["origin"], branches: %w[feat/cart main origin/main],
                                        heads: { "origin" => "main" }), git.refs
  end

  def test_should_name_no_default_branch_for_a_remote_without_one
    conflicting
    @repo.git("remote", "add", "origin", File.join(@repo.dir, "remote.git"))

    assert_equal({}, git.refs.heads)
  end

  def test_should_leave_no_object_behind_when_merging
    conflicting
    before = @repo.git("count-objects")
    git.merge_tree(WORK, TRUNK)

    assert_equal before, @repo.git("count-objects")
  end

  def test_should_give_git_s_messages_about_a_conflict
    conflicting

    assert_includes git.explain(WORK, TRUNK).messages, "CONFLICT (content): Merge conflict in shared.txt"
  end

  def test_should_give_each_conflicted_file_as_the_merge_leaves_it
    conflicting

    assert_match(/<<<<<<< .*\n2\n=======\nTWO\n>>>>>>> /, git.explain(WORK, TRUNK).files["shared.txt"])
  end

  def test_should_leave_no_object_behind_when_explaining
    conflicting
    before = @repo.git("count-objects")
    git.explain(WORK, TRUNK)

    assert_equal before, @repo.git("count-objects")
  end

  def test_should_name_no_top_directory_outside_a_repository
    assert_nil FunCi::Trunk::Git.new(Dir.tmpdir).toplevel
  end

  def test_should_say_when_a_ref_last_moved
    conflicting

    assert_equal Time.at(TRUNK_MOVED_AT), git.moved_at(TRUNK)
  end

  def test_should_say_when_its_commit_was_made_for_a_ref_git_keeps_no_log_of
    @repo.commit("refs/fun-ci/trunk/origin/main", { "a.txt" => "a\n" }, at: OWN_TRUNK_MADE_AT)
         .import(moved_at: TRUNK_MOVED_AT)

    assert_equal Time.at(OWN_TRUNK_MADE_AT), git.moved_at("refs/fun-ci/trunk/origin/main")
  end

  private

  def git = FunCi::Trunk::Git.new(@repo.dir)

  # The trunk and the work both change the seed's second line.
  def conflicting
    @repo.commit("refs/heads/main", { "shared.txt" => "one\ntwo\nthree\n" }, at: SEEDED_AT)
         .commit(TRUNK, { "shared.txt" => "one\nTWO\nthree\n" }, at: SEEDED_AT + 1, from: "refs/heads/main")
         .commit(WORK, { "shared.txt" => "one\n2\nthree\n" }, at: SEEDED_AT + 2, from: "refs/heads/main")
         .import(moved_at: TRUNK_MOVED_AT)
  end
end
