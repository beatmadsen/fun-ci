# frozen_string_literal: true

# Mutineer warns of each `ignore:` entry of .mutineer.yml that matched no
# mutant of its run's sources. A run of the lines changed since a revision
# has the changed files alone as sources (script/mutation_tasks.rb), so it
# warns of every entry for another file; a dry run over all of lib warns only
# of the stale ones, and only their warnings are kept.
module MutineerWarnings
  UNMATCHED = /\A\[mutineer\] ignore entry (\h+) matched no mutant in this run's sources/

  # The ids of the entries a run's output warns of as matching no mutant.
  def self.unmatched(output) = output.lines.filter_map { |line| line[UNMATCHED, 1] }

  # Whether a line of a changed-lines run is printed: any but the warning of
  # an entry a dry run over all of lib (`stale`, its warned ids) matched.
  def self.kept?(line, stale)
    id = line[UNMATCHED, 1]
    id.nil? || stale.include?(id)
  end
end
