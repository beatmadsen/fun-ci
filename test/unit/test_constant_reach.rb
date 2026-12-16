# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/constant_reach"

# Where a file names a lib constant defined in a file its requires don't
# reach, on a made-up tree of path to text.
class TestConstantReach < Minitest::Test
  JOB = "module FunCi\n  module Jobs\n    class Job\n    end\n  end\nend\n"
  LIB = { "lib/fun_ci/jobs/job.rb" => JOB }.freeze

  def test_should_name_a_lib_constant_named_where_no_require_reaches_its_file
    files = LIB.merge("test/unit/test_a.rb" => "\nFunCi::Jobs::Job.new\n")

    assert_equal ["test/unit/test_a.rb:2 names FunCi::Jobs::Job, defined in lib/fun_ci/jobs/job.rb"],
                 offences(files, "test/unit/test_a.rb")
  end

  def test_should_name_none_where_a_chain_of_requires_reaches_its_file
    files = LIB.merge("test/unit/test_a.rb" => "require_relative \"../support/kit\"\nFunCi::Jobs::Job.new\n",
                      "test/support/kit.rb" => "require \"fun_ci/jobs/job\"\n")

    assert_empty offences(files, "test/unit/test_a.rb")
  end

  def test_should_look_a_short_name_up_in_the_modules_around_it
    files = LIB.merge("lib/fun_ci/agent/a.rb" => "module FunCi\n  module Agent\n    Jobs::Job\n  end\nend\n")

    assert_equal ["lib/fun_ci/agent/a.rb:3 names FunCi::Jobs::Job, defined in lib/fun_ci/jobs/job.rb"],
                 offences(files, "lib/fun_ci/agent/a.rb")
  end

  def test_should_name_each_file_that_opens_a_class_its_requires_miss
    files = LIB.merge("lib/fun_ci/jobs/more.rb" => JOB,
                      "test/unit/test_a.rb" => "require \"fun_ci/jobs/job\"\nFunCi::Jobs::Job.new\n")

    assert_equal ["test/unit/test_a.rb:2 names FunCi::Jobs::Job, defined in lib/fun_ci/jobs/more.rb"],
                 offences(files, "test/unit/test_a.rb")
  end

  def test_should_not_take_a_class_a_file_opens_for_a_name_it_uses
    files = LIB.merge("lib/fun_ci/jobs/more.rb" => JOB)

    assert_empty offences(files, "lib/fun_ci/jobs/more.rb")
  end

  private

  def offences(files, path) = ConstantReach.over(files, files.keys.grep(%r{\Alib/})).offences(path)
end
