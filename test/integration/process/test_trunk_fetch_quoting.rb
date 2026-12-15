# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/trunk_repos"
require "fun_ci/trunk/fetch"

# The fetch's one-line shell keeps every name whole: a project folder holding
# a space and a quote, and a remote and a branch holding a quote (git allows
# no space in either).
class TestTrunkFetchQuoting < Minitest::Test
  REF = FunCi::Trunk::Ref.new(remote: "o'rigin", branch: "it's")

  def setup
    @tmp = Dir.mktmpdir
    @repos = TrunkRepos.new(File.join(@tmp, "it's a project")).tap do |repos|
      FileUtils.mkdir_p(File.join(@tmp, "it's a project"))
      repos.seed("a.txt" => "a\n")
    end
    @repos.git(@repos.project, "remote", "rename", "origin", "o'rigin")
  end

  def teardown = FileUtils.rm_rf(@tmp)

  def test_should_fetch_a_branch_of_a_remote_whose_names_hold_a_quote_into_a_folder_holding_a_space
    upstream = @repos.upstream("a.txt" => "b\n")
    @repos.git(File.join(@repos.project, "..", "teammate"), "push", "-q", "origin", "main:it's")
    fetcher = FunCi::Trunk::Fetch.new(@repos.project, env: {})
    begun = fetcher.start(REF)
    fetcher.finish(begun, deadline: 20)
    fetcher.release(begun)

    assert_equal upstream, rev("refs/fun-ci/trunk/o'rigin/it's")
  end

  private

  def rev(ref) = @repos.git(@repos.project, "rev-parse", ref).strip
end
