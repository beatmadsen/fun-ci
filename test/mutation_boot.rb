# frozen_string_literal: true

# Boot file for the mutation lane (see .mutineer.yml): every constant a
# mutant can touch has to be loaded here, before mutineer forks per mutant.
# Coverage restarts first, counting every line a statement spans
# (support/statement_coverage), so a mutant on a line a statement continues
# onto that no test evaluates is scored as a survivor, not left out as
# uncovered. What finished runs left running is stopped here, once, rather
# than by each process the lane forks.
#
# Mutineer (1.9 on) copies each forked child's stdout and stderr through a
# thread that hides DATABASE_URL passwords, and at the child's exit! waits for
# that pipe to close. StrayStderrGuard keeps a copy of the child's stderr, so
# it never closes, and each mutant's child waited 0.14 to 0.27 s. This project
# has no DATABASE_URL to hide: the copier goes before the first fork, and
# before the baseline report below takes its copy of stderr.
Mutineer::OutputFilter.uninstall if defined?(Mutineer::OutputFilter)
require_relative "support/mutation_scope"
require_relative "support/statement_coverage"
require_relative "support/confinement_guard"
ConfinementGuard.remove_roots_of_finished_runs
StatementCoverage.install
MutationScope.sources.each { |path| require File.join(MutationScope::ROOT, path) }

# A failing run of the unmutated tests names its tests and failures on the
# lane's stderr (support/baseline_report). Mutineer arms a mutant's run to
# stop at its first failure, and a --matrix run to record each outcome.
require_relative "support/baseline_report"
BaselineReport.install($stderr.dup, armed: lambda {
  [Mutineer::MinitestIntegration::StopAtFirstFailure, Mutineer::MinitestIntegration::KillRecorder].any?(&:armed_here?)
})
