# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/fake_git"
require_relative "../support/noting_git"
require "fun_ci/console/checkout_lookup"
require "tmpdir"

# Which repository each board project is a checkout of, whose job runs the
# console shows (acceptance-tests.md, AT-14.22): asked of git once a session.
# The jobs a commit holds (AT-13.34) are asked of git once per commit.
class TestCheckoutLookup < Minitest::Test
  def setup
    @dir = Dir.mktmpdir
    @asked = []
    @job_revs = []
    @lookup = FunCi::Console::CheckoutLookup.new(git: lambda { |dir|
      @asked << dir
      NotingGit.new(FakeGit.new(dir, repository: "/repositories/shop/.git"), @job_revs)
    })
  end

  def teardown = FileUtils.remove_entry(@dir)

  def test_should_name_the_repository_git_names_for_the_project
    assert_equal "/repositories/shop/.git", @lookup.of(@dir).repository
  end

  def test_should_ask_git_once_however_often_the_board_reads_a_project
    @lookup.of(@dir)
    @lookup.of(@dir)

    assert_equal [@dir], @asked
  end

  def test_should_name_no_repository_for_a_project_whose_directory_is_gone
    assert_nil @lookup.of(File.join(@dir, "gone")).repository
  end

  def test_should_ask_git_once_for_the_jobs_of_a_commit_however_often_the_board_reads_them
    @lookup.jobs(@dir, "abc1234")
    @lookup.jobs(@dir, "abc1234")

    assert_equal %w[abc1234], @job_revs
  end

  def test_should_ask_git_again_for_the_jobs_of_a_newer_commit
    @lookup.jobs(@dir, "abc1234")
    @lookup.jobs(@dir, "def5678")

    assert_equal %w[abc1234 def5678], @job_revs
  end

  def test_should_hold_no_jobs_for_a_project_whose_directory_is_gone
    assert_empty @lookup.jobs(File.join(@dir, "gone"), "abc1234")
  end
end
