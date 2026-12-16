# frozen_string_literal: true

# The Ruby mutation lane's tasks, which the Rakefile loads.
require_relative "../test/support/mutation_scope"
MUTATED = MutationScope.sources

# Mutineer runs a mutant's covering tests serially and kills a run that passes
# ten seconds. It is handed only the tests that can run lib code; `rake test`
# runs them all.
def mutation_tests = MutationScope.tests(FileList[TEST_LANES.fetch("test")].exclude("test/test_helper.rb").to_a)

def mutineer(sources, tests, *extra)
  test_args = tests.flat_map { |file| ["--test", file] }
  command = ["bundle", "exec", "mutineer", "run", *sources, *test_args, "--strategy", "redefine", *extra]
  sh({ "MUTATION_TESTING" => "1", "RUBYOPT" => "-Ilib -Itest" }, *command, verbose: false)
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
# the changed files alone and the tests that can load one of them.
def mutate_changed(rev)
  sources = changed_since(rev)
  return puts("No lib file changed since #{rev}: no mutants to run.") if sources.empty?

  mutineer(sources, MutationScope.tests_reaching(mutation_tests, sources), "--since", rev)
end

desc "Mutation testing over lib (Ruby >= 3.4); fails below the threshold in .mutineer.yml"
task(:mutation) { mutineer(MUTATED, mutation_tests) }

namespace :mutation do
  desc "Mutation testing over lines changed since REV (HEAD by default); a prompt to look, not a verdict"
  task(:changed, [:rev]) { |_, args| mutate_changed(args[:rev] || "HEAD") }
end
