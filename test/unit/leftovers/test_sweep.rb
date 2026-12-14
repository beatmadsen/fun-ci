# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/leftovers/sweep"

# The sweep removes the leftovers kind by kind, in the catalogue's order, each
# kind listing its own once the kinds before it removed theirs, and goes on past
# a leftover in use or one whose removal raised (acceptance-tests.md, AT-14.9).
class TestLeftoverSweep < Minitest::Test
  MACHINE = FunCi::Leftovers::Machine.new(state_dir: "/state", db: nil, now: Time.at(0))

  # A kind with one leftover at a path, whose removal answers `answer`, or
  # raises it when it is an error; it writes each listing and removal in a log.
  class FakeKind
    def initialize(path, answer, log)
      @path = path
      @answer = answer
      @log = log
    end

    def new(_machine) = self

    def leftovers
      @log << "list #{@path}"
      [FunCi::Leftovers::Leftover.new(kind: self, path: @path, reason: "fake", bytes: 0)]
    end

    def remove(leftover)
      @log << "remove #{leftover.path}"
      raise @answer if @answer.is_a?(StandardError)

      @answer
    end
  end

  def setup = @log = []

  def test_should_remove_the_leftovers_in_the_catalogue_s_order
    outcome = sweep(kind("/state/b"), kind("/state/a"))

    assert_equal ["/state/b", "/state/a"], removed(outcome)
  end

  def test_should_list_a_kind_once_the_kinds_before_it_removed_theirs
    sweep(kind("/state/a"), kind("/state/b"))

    assert_equal ["list /state/a", "remove /state/a", "list /state/b", "remove /state/b"], @log
  end

  def test_should_keep_an_error_and_go_on
    outcome = sweep(kind("/state/a", RuntimeError.new("denied")), kind("/state/b"))

    assert_equal [["/state/a"], ["/state/b"]], [outcome.errors.map { |step| step.leftover.path }, removed(outcome)]
  end

  def test_should_keep_a_kind_s_listing_failure_and_go_on
    failing = kind("/state/a")
    failing.define_singleton_method(:leftovers) { raise "locked" }
    outcome = sweep(failing, kind("/state/b"))

    assert_equal [[failing], ["/state/b"]], [outcome.errors.map(&:kind), removed(outcome)]
  end

  def test_should_keep_a_leftover_in_use
    outcome = sweep(kind("/state/a", :in_use))

    assert_equal ["/state/a"], outcome.in_use.map(&:path)
  end

  def test_should_tell_each_removal_as_it_happens
    told = []
    telling(kind("/state/a"), kind("/state/b", :in_use)) { |step| told << [@log.size, step.leftover.path] }

    assert_equal [[2, "/state/a"], [4, "/state/b"]], told
  end

  private

  def kind(path, answer = :removed) = FakeKind.new(path, answer, @log)
  def removed(outcome) = outcome.removed.map(&:path)
  def sweep(*kinds) = telling(*kinds) { nil }
  def telling(*kinds, &) = FunCi::Leftovers::Sweep.new(MACHINE, kinds: kinds).remove(&)
end
