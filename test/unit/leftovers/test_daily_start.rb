# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/leftovers/daily_start"

# A background run starts the daily cleanup once its foreground stages are
# done (acceptance-tests.md, AT-14.19): in a process group of its own with its
# streams thrown away, and kills that group if it hasn't ended within the
# watchdog's limit.
class TestDailyStart < Minitest::Test
  PID = 4242

  # Stands in for the processes: answers PID to a spawn and `ended` to a
  # wait, and logs each call; raises `error` on a spawn when given one.
  class FakeProcess
    attr_reader :log

    def initialize(ended: true, error: nil)
      @ended = ended
      @error = error
      @log = []
    end

    def spawn(command)
      raise @error if @error

      @log << [:spawn, command]
      PID
    end

    def ended_within?(pid, seconds)
      @log << [:wait, pid, seconds]
      @ended
    end

    def kill_group(pid) = @log << [:kill_group, pid]
  end

  def test_should_spawn_nothing_when_no_cleanup_is_due
    process = FakeProcess.new
    start(process, due: false)

    assert_empty process.log
  end

  # Under nice 19 on a Linux machine with every core busy, one transaction
  # held SQLite's write lock for 14 s, past the 5 s other connections wait.
  def test_should_start_the_gem_s_own_fun_ci_at_fun_ci_s_own_priority
    command = spawned(FakeProcess.new)

    assert_equal [RbConfig.ruby, FunCi::EXE], command.first(2)
  end

  def test_should_start_the_daily_cleanup_of_the_leftovers
    command = spawned(FakeProcess.new)

    assert_equal %w[prune --leftovers --daily], command.last(3)
  end

  def test_should_wait_for_the_cleanup_within_five_minutes
    process = FakeProcess.new
    start(process)

    assert_equal [:wait, PID, 300], process.log[1]
  end

  def test_should_kill_the_cleanup_s_group_when_it_runs_past_the_limit
    process = FakeProcess.new(ended: false)
    start(process)

    assert_equal [:kill_group, PID], process.log.last
  end

  def test_should_leave_a_cleanup_that_ended_in_time
    process = FakeProcess.new
    start(process)

    assert_equal 2, process.log.size
  end

  def test_should_swallow_an_error_while_starting
    start(FakeProcess.new(error: Errno::ENOENT.new("taskpolicy")))

    pass
  end

  private

  def spawned(process)
    start(process)
    process.log.first.last
  end

  def start(process, due: true)
    FunCi::Leftovers::DailyStart.new("/state/db.sqlite3", due: -> { due }, process: process).call
  end
end
