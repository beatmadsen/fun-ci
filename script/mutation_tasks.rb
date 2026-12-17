# frozen_string_literal: true

# The Ruby mutation lane's tasks, which the Rakefile loads.
require "open3"
require_relative "../test/support/mutation_scope"
require_relative "mutineer_warnings"
MUTATED = MutationScope.sources

# Mutineer runs a mutant's covering tests serially and kills a run that passes
# ten seconds. It is handed only the tests that can run lib code; `rake test`
# runs them all.
def mutation_tests = MutationScope.tests(FileList[TEST_LANES.fetch("test")].exclude("test/test_helper.rb").to_a)

MUTATION_ENV = { "MUTATION_TESTING" => "1", "RUBYOPT" => "-Ilib -Itest" }.freeze

def mutineer_command(sources, tests, *extra)
  test_args = tests.flat_map { |file| ["--test", file] }
  ["bundle", "exec", "mutineer", "run", *sources, *test_args, "--strategy", "redefine", *extra]
end

def mutineer(sources, tests, *extra) = sh(MUTATION_ENV, *mutineer_command(sources, tests, *extra), verbose: false)

# The ignore entries a dry run over all of lib (about a second) warns of as
# matching no mutant: the stale ones.
def stale_ignores
  output, status = Open3.capture2e(MUTATION_ENV, *mutineer_command(MUTATED, [], "--dry-run"))
  abort "mutineer's dry run over lib failed:\n#{output}" unless status.success?
  MutineerWarnings.unmatched(output)
end

# Runs mutineer over some of lib, printing all it prints, stderr too, but
# the warnings of ignore entries a mutant elsewhere in lib matches.
def mutineer_over_some(sources, tests, *extra)
  stale = stale_ignores
  $stdout.sync = true
  IO.popen(MUTATION_ENV, mutineer_command(sources, tests, *extra), err: %i[child out]) do |output|
    output.each_line { |line| print line if MutineerWarnings.kept?(line, stale) }
  end
  abort "mutineer failed (#{Process.last_status.exitstatus})" unless Process.last_status.success?
end

def git_lines(*args)
  lines = IO.popen(["git", *args], &:readlines)
  abort "git #{args.join(" ")} failed" unless Process.last_status.success?
  lines.map(&:chomp)
end

# The lib files that differ from REV in the work tree, new ones included, as
# mutineer's --since reads them: its mutants are on their changed lines alone.
def changed_since(rev)
  changed = git_lines("diff", "--name-only", rev, "--", "lib")
  added = git_lines("ls-files", "--others", "--exclude-standard", "lib")
  (changed + added).uniq & MUTATED
end

# Mutineer captures every test it is handed, then checks together every one
# that covers a source, before any mutant. So a changed-lines run hands it
# the changed files alone and the tests that can load one of them. Mutineer
# then warns of each ignore entry for another file, as matching no mutant of
# this run's sources; only the warnings of stale entries are kept. Handing
# it all of lib instead, mutating the changed lines alone, warned of none,
# but its check covered twice the tests and took a sixth longer over 22
# commits.
def mutate_changed(rev)
  sources = changed_since(rev)
  return puts("No lib file changed since #{rev}: no mutants to run.") if sources.empty?

  mutineer_over_some(sources, MutationScope.tests_reaching(mutation_tests, sources), "--since", rev)
end

desc "Mutation testing over lib (Ruby >= 3.4); fails below the threshold in .mutineer.yml"
task(:mutation) { mutineer(MUTATED, mutation_tests) }

namespace :mutation do
  desc "Mutation testing over lines changed since REV (HEAD by default); a prompt to look, not a verdict"
  task(:changed, [:rev]) { |_, args| mutate_changed(args[:rev] || "HEAD") }
end
