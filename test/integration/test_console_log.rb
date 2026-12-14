# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/console/console_log"
require "tmpdir"

# Where the console writes what the renderer got wrong, since the terminal
# belongs to the renderer and stderr would draw over it.
class TestConsoleLog < Minitest::Test
  def setup
    @project = Dir.mktmpdir
    two_pm_in_copenhagen = Time.new(2026, 9, 25, 14, 0, 5, "+02:00")
    @log = FunCi::Console::ConsoleLog.new(project_dir: @project, clock: -> { two_pm_in_copenhagen })
  end

  def teardown = FileUtils.rm_rf(@project)

  def lines = File.readlines(File.join(@project, ".fun-ci", "console.log"), chomp: true)

  def test_should_write_the_line_to_the_project_s_console_log
    @log.write("renderer error terminal: no tty")

    assert_match(/renderer error terminal: no tty\z/, lines.last)
  end

  def test_should_keep_the_log_out_of_git
    @log.write("x")

    assert_equal "console.log\n", File.read(File.join(@project, ".fun-ci", ".gitignore"))
  end

  def test_should_leave_a_gitignore_the_project_has_alone
    FileUtils.mkdir_p(File.join(@project, ".fun-ci"))
    File.write(File.join(@project, ".fun-ci", ".gitignore"), "mine\n")
    @log.write("x")

    assert_equal "mine\n", File.read(File.join(@project, ".fun-ci", ".gitignore"))
  end

  def test_should_stamp_the_line_with_the_clock_s_time_in_utc
    @log.write("x")

    assert_equal "2026-09-25T12:00:05Z x", lines.last
  end

  def test_should_keep_the_lines_written_before
    @log.write("first")
    @log.write("second")

    assert_equal 2, lines.size
  end

  def log_path = File.join(@project, ".fun-ci", "console.log")

  def numbered_lines(count) = Array.new(count) { |n| "#{n.to_s.rjust(7, "0")} #{"x" * 92}" }

  def put_log(lines)
    FileUtils.mkdir_p(File.dirname(log_path))
    File.write(log_path, lines.map { |line| "#{line}\n" }.join)
  end

  # 11,001 lines of 101 bytes: the newest half starts inside line 5,500, so
  # the log keeps from line 5,501.
  def test_should_start_the_kept_half_at_the_first_whole_line_of_the_newest_half
    put_log(numbered_lines(11_001))
    @log.trim

    assert_equal "0005501", lines.first[0, 7]
  end

  def test_should_keep_the_newest_line_when_trimming
    put_log(numbered_lines(11_001))
    @log.trim

    assert_equal "0011000", lines.last[0, 7]
  end

  # 11,000 lines of 101 bytes: the newest half starts exactly at line 5,500.
  def test_should_keep_the_line_the_newest_half_starts_at
    put_log(numbered_lines(11_000))
    @log.trim

    assert_equal "0005500", lines.first[0, 7]
  end

  def test_should_leave_a_log_of_exactly_a_megabyte_alone
    FileUtils.mkdir_p(File.dirname(log_path))
    File.write(log_path, "#{"x" * ((1024 * 1024) - 1)}\n")
    @log.trim

    assert_equal 1024 * 1024, File.size(log_path)
  end

  def test_should_leave_a_smaller_log_alone
    put_log(numbered_lines(10_000))
    before = File.size(log_path)
    @log.trim

    assert_equal before, File.size(log_path)
  end

  def test_should_leave_no_temporary_file_beside_the_trimmed_log
    put_log(numbered_lines(11_000))
    @log.trim

    assert_equal ["console.log"], Dir.children(File.dirname(log_path))
  end

  def test_should_do_nothing_when_there_is_no_log
    @log.trim

    refute File.exist?(log_path)
  end
end
