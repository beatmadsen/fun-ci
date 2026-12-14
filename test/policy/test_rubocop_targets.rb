# frozen_string_literal: true

require_relative "../test_helper"
require "yaml"

# RuboCop judges the project's sources, not what a build leaves behind:
# `cargo package` copies the renderer's crate under renderer/target/, its
# Ruby tools among it, and a copy stays as it was when it was packaged.
# The patterns are matched the way RuboCop matches them (File.fnmatch? with
# these flags); loading RuboCop itself would patch String for every test.
class TestRubocopTargets < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)
  AS_RUBOCOP = File::FNM_PATHNAME | File::FNM_EXTGLOB

  def test_should_leave_out_a_ruby_file_in_the_renderer_s_build_output
    assert left_out?("renderer/target/package/fun-ci-renderer-0.1.0/tools/mutation_score.rb")
  end

  def test_should_judge_the_renderer_s_own_ruby_tools
    refute left_out?("renderer/tools/mutation_score.rb")
  end

  private

  def left_out?(path)
    patterns = YAML.safe_load_file(File.join(ROOT, ".rubocop.yml")).dig("AllCops", "Exclude")
    patterns.any? { |pattern| File.fnmatch?(pattern, path, AS_RUBOCOP) }
  end
end
