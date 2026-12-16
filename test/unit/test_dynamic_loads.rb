# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/dynamic_loads"

# Which calls load a file by something a walk over requires can't read.
class TestDynamicLoads < Minitest::Test
  def test_should_name_a_require_of_a_path_built_at_run_time
    assert_equal ["a.rb:2"], DynamicLoads.new("x = 1\nrequire File.join(root, \"b\")\n", "a.rb").lines
  end

  def test_should_name_a_load_through_kernel
    assert_equal ["a.rb:1"], DynamicLoads.new("Kernel.load(path)\n", "a.rb").lines
  end

  def test_should_name_none_for_a_require_of_a_literal
    assert_empty DynamicLoads.new("require \"fun_ci/cli\"\nrequire_relative \"kit\"\n", "a.rb").lines
  end

  def test_should_name_none_for_text_that_reads_like_a_require
    assert_empty DynamicLoads.new("SCRIPT = <<~RUBY\n  require \#{path.inspect}\nRUBY\n", "a.rb").lines
  end

  def test_should_name_none_for_a_load_another_object_answers
    assert_empty DynamicLoads.new("YAML.load(text)\n", "a.rb").lines
  end
end
