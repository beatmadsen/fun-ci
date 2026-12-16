# frozen_string_literal: true

require_relative "require_graph"
require_relative "require_walk"

# What the mutation lane mutates: all of lib/. The Rakefile mutates these
# files and test/mutation_boot.rb loads them, so a mutant never reopens a
# constant the boot did not define. And the test files it hands mutineer:
# those that can run lib code in their own process (RequireWalk). Mutineer
# captures each file it is handed before any mutant, and a file that runs no
# lib code covers no line, so it could never be picked for one.
module MutationScope
  ROOT = File.expand_path("../..", __dir__)

  def self.sources = Dir.glob("lib/**/*.rb", base: ROOT).sort

  def self.tests(files) = files.select { |file| walk(file).reaches_lib? }

  def self.tests_left_out(files) = files - tests(files)

  # Those of the test +files+ whose requires reach one of the +changed+ lib
  # files: no other test can run a line of them, so no other can kill a mutant
  # of `mutation:changed`.
  def self.tests_reaching(files, changed, graph = RequireGraph.new(method(:text)))
    files.select { |file| graph.closure(file).intersect?(changed) }
  end

  # The require-like lines of the files the left-out tests reach that the walk
  # could not follow: through one of them a left-out test might run lib code.
  def self.unreadable_requires(files) = tests_left_out(files).flat_map { |file| walk(file).unreadable_requires }.uniq

  def self.walk(file) = RequireWalk.new(method(:text), file)

  # A file's text by its path from the root, nil when there is none.
  def self.text(path)
    full = File.join(ROOT, path)
    File.read(full) if File.file?(full)
  end
end
