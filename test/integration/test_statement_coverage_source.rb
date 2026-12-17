# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/statement_coverage"

# The mutation lane's boot reads the lines of every file coverage measures,
# once (test/mutation_boot.rb), and each test file and mutant it forks folds
# its coverage with them, reading no file again.
class TestStatementCoverageSource < Minitest::Test
  def test_should_answer_a_file_s_lines_as_first_read_after_the_file_changed
    path = File.join(Dir.mktmpdir, "source.rb")
    File.write(path, "first\n")
    StatementCoverage.source(path)
    File.write(path, "second\n")

    assert_equal ["first\n"], StatementCoverage.source(path)
  end
end
