# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/require_walk"

# Whether a test file can run code under lib/ in the test process, read from
# the text of the files it requires, on a made-up tree of path to text.
class TestRequireWalk < Minitest::Test
  HELPER = <<~RUBY
    module DatabaseTestSetup
      def setup_test_db = FunCi::Persistence::Database
    end
  RUBY

  def test_should_reach_lib_from_a_test_that_names_a_fun_ci_constant
    files = { "test/unit/test_a.rb" => "assert FunCi::Cli\n" }

    assert RequireWalk.new(files, "test/unit/test_a.rb").reaches_lib?
  end

  def test_should_reach_lib_from_a_test_that_requires_a_file_under_lib
    files = { "test/unit/test_a.rb" => "require \"fun_ci/cli\"\n", "lib/fun_ci/cli.rb" => "" }

    assert RequireWalk.new(files, "test/unit/test_a.rb").reaches_lib?
  end

  def test_should_reach_lib_through_a_support_file_the_test_requires
    files = { "test/unit/test_a.rb" => "require_relative \"../support/kit\"\n",
              "test/support/kit.rb" => "require_relative \"probe\"\n",
              "test/support/probe.rb" => "FunCi::Cli\n" }

    assert RequireWalk.new(files, "test/unit/test_a.rb").reaches_lib?
  end

  def test_should_reach_lib_through_a_helper_beside_the_test
    files = { "test/acceptance/test_a.rb" => "require_relative \"client\"\n",
              "test/acceptance/client.rb" => "require \"fun_ci/cli\"\n", "lib/fun_ci/cli.rb" => "" }

    assert RequireWalk.new(files, "test/acceptance/test_a.rb").reaches_lib?
  end

  def test_should_not_reach_lib_from_a_test_that_names_neither
    files = { "test/policy/test_a.rb" => "require \"json\"\nassert File.exist?(\"Rakefile\")\n" }

    refute RequireWalk.new(files, "test/policy/test_a.rb").reaches_lib?
  end

  def test_should_not_follow_the_test_helper_every_test_requires
    files = { "test/policy/test_a.rb" => "require_relative \"../test_helper\"\n", "test/test_helper.rb" => HELPER }

    refute RequireWalk.new(files, "test/policy/test_a.rb").reaches_lib?
  end

  def test_should_not_take_a_name_that_only_begins_with_fun_ci_for_a_fun_ci_constant
    files = { "test/policy/test_a.rb" => "include FunCiTestProject\n" }

    refute RequireWalk.new(files, "test/policy/test_a.rb").reaches_lib?
  end

  def test_should_end_a_walk_through_files_that_require_each_other
    files = { "test/policy/test_a.rb" => "require_relative \"b\"\n",
              "test/policy/b.rb" => "require_relative \"test_a\"\n" }

    refute RequireWalk.new(files, "test/policy/test_a.rb").reaches_lib?
  end

  def test_should_name_a_require_it_cannot_read_as_a_literal
    files = { "test/policy/test_a.rb" => "require File.join(root, \"lib/fun_ci/cli\")\n" }

    assert_equal ["test/policy/test_a.rb: require File.join(root, \"lib/fun_ci/cli\")"],
                 RequireWalk.new(files, "test/policy/test_a.rb").unreadable_requires
  end

  def test_should_name_a_load_since_it_follows_none
    files = { "test/policy/test_a.rb" => "load \"script/tasks.rb\"\n" }

    assert_equal ["test/policy/test_a.rb: load \"script/tasks.rb\""],
                 RequireWalk.new(files, "test/policy/test_a.rb").unreadable_requires
  end

  def test_should_name_no_literal_require_of_a_file_outside_the_repository
    files = { "test/policy/test_a.rb" => "require \"json\"\nrequire_relative \"../../../elsewhere\"\n" }

    assert_empty RequireWalk.new(files, "test/policy/test_a.rb").unreadable_requires
  end

  def test_should_name_a_require_it_cannot_read_in_a_file_the_test_requires
    files = { "test/policy/test_a.rb" => "require_relative \"kit\"\n", "test/policy/kit.rb" => "require path\n" }

    assert_equal ["test/policy/kit.rb: require path"],
                 RequireWalk.new(files, "test/policy/test_a.rb").unreadable_requires
  end
end
