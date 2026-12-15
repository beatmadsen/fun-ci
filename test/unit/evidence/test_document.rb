# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/evidence/document"
require "fun_ci/evidence/findings"

# The evidence of a failed stage, as `fun-ci why` shows it.
class TestDocument < Minitest::Test
  DOCUMENT = FunCi::Evidence::Document
  GIT_SAYS = "git worktree add: fatal: unable to read tree"

  def test_should_credit_a_stage_s_kept_failures_to_test_reports
    failure = { file: "a.rb", line: 3, test: "t", message: "m" }

    assert_equal [failure.merge(extractor: "test-reports")], DOCUMENT.legacy(tail: nil, failures: [failure]).failures
  end

  def test_should_make_a_stage_s_kept_tail_an_excerpt_of_output_tail
    assert_equal [{ title: "The output's last lines", location: "output", lines: %w[one two],
                    extractor: "output-tail" }],
                 DOCUMENT.legacy(tail: "one\ntwo\n", failures: []).excerpts
  end

  def test_should_have_no_excerpt_when_no_tail_was_kept
    assert_empty DOCUMENT.legacy(tail: nil, failures: []).excerpts
  end

  def test_should_keep_one_failure_per_test_file_and_line
    failure = { file: "a.rb", line: 3, test: "t", message: "m" }
    parts = [["junit-files", FunCi::Evidence::Findings.new(failures: [failure])],
             ["command", FunCi::Evidence::Findings.new(failures: [failure.merge(message: "again")])]]

    assert_equal(["junit-files"], DOCUMENT.assemble(parts, problems: [], chosen: []).failures.map do |f|
      f[:extractor]
    end)
  end

  def test_should_keep_why_a_stage_never_ran_as_a_fact_named_not_run
    assert_equal [{ name: "not run", value: GIT_SAYS, extractor: "fun-ci" }], DOCUMENT.unrun(GIT_SAYS).facts
  end

  def test_should_say_why_its_stage_never_ran
    assert_equal GIT_SAYS, DOCUMENT.unrun(GIT_SAYS).unrun_reason
  end

  def test_should_have_no_reason_a_stage_never_ran_when_it_ran
    assert_nil DOCUMENT.broken("the extractor timed out").unrun_reason
  end
end
