# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/fake_git"
require "fun_ci/console/checkout_lookup"
require "tmpdir"

# Which repository each board project is a checkout of, whose job runs the
# console shows (acceptance-tests.md, AT-14.22): asked of git once a session.
class TestCheckoutLookup < Minitest::Test
  def setup
    @dir = Dir.mktmpdir
    @asked = []
    @lookup = FunCi::Console::CheckoutLookup.new(git: lambda { |dir|
      @asked << dir
      FakeGit.new(dir, repository: "/repositories/shop/.git")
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
end
