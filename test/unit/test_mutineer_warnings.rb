# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../../script/mutineer_warnings"

# Which of mutineer's lines a run of the changed lines prints: of its
# warnings that an ignore entry matched no mutant, only those of the entries
# a run over all of lib warned of too.
class TestMutineerWarnings < Minitest::Test
  # As mutineer 1.11.0 prints it.
  def unmatched_line(id)
    "[mutineer] ignore entry #{id} matched no mutant in this run's sources and operators. " \
      "If those cover its code, the entry is stale: remove it.\n"
  end

  def test_should_drop_the_warning_of_an_entry_a_mutant_elsewhere_in_lib_matches
    refute MutineerWarnings.kept?(unmatched_line("0c54f5d6e918"), [])
  end

  def test_should_keep_the_warning_of_an_entry_no_mutant_in_lib_matches
    assert MutineerWarnings.kept?(unmatched_line("0c54f5d6e918"), ["0c54f5d6e918"])
  end

  def test_should_keep_every_other_line
    assert MutineerWarnings.kept?("[mutineer] 8/71 mutants (11%)\n", [])
  end

  def test_should_name_the_entries_a_run_warns_of_as_matching_no_mutant
    output = "#{unmatched_line("0c54f5d6e918")}[mutineer] 8/71 mutants (11%)\n#{unmatched_line("c85e28dc1ce8")}"

    assert_equal %w[0c54f5d6e918 c85e28dc1ce8], MutineerWarnings.unmatched(output)
  end
end
