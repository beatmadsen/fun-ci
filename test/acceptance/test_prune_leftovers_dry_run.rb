# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/cli"
require "stringio"

# `fun-ci prune --leftovers --dry-run` lists every leftover on the machine and
# writes nothing (acceptance-tests.md, AT-14.4), here a branch's turn files
# nobody has used for two days (AT-14.5).
class TestPruneLeftoversDryRun < Minitest::Test
  TURNS = "projects/app-0123456789ab/slow/0123456789abcdef"
  TWO_DAYS_AGO = Time.now - (2 * 86_400)

  def setup
    @state = Dir.mktmpdir("state")
    @elsewhere = Dir.mktmpdir("elsewhere")
  end

  def teardown
    FileUtils.rm_rf(@state)
    FileUtils.rm_rf(@elsewhere)
  end

  def test_should_list_an_idle_branch_s_turn_files_with_their_size
    leave_idle_turn_files

    assert_match(/^ *\d+(\.\d)?[BKMG]  #{Regexp.escape(TURNS)}  /, dry_run)
  end

  def test_should_leave_them_in_place
    leave_idle_turn_files
    dry_run

    assert_equal ["#{TURNS}.lock", TURNS].sort, Dir.glob("projects/*/slow/*", base: @state).sort
  end

  def test_should_say_no_leftovers_when_none
    assert_includes dry_run, "No leftovers.\n"
  end

  def test_should_make_no_database
    dry_run

    refute_path_exists File.join(@state, "db.sqlite3")
  end

  private

  def leave_idle_turn_files
    queue = File.join(@state, TURNS)
    FileUtils.mkdir_p(queue)
    FileUtils.touch("#{queue}.lock")
    File.utime(TWO_DAYS_AGO, TWO_DAYS_AGO, queue, "#{queue}.lock")
  end

  def dry_run
    io = FunCi::Pipeline::Io.new(stdout: StringIO.new, stderr: StringIO.new)
    Dir.chdir(@elsewhere) { FunCi::Cli.run(%w[prune --leftovers --dry-run], io: io, db_dir: @state) }
    io.stdout.string
  end
end
