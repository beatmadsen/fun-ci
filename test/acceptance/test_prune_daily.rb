# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/cli"
require "fun_ci/persistence/database"
require "fun_ci/persistence/leftover_sweeps"
require "stringio"

# `fun-ci prune --leftovers --daily`, which a background run starts once a day:
# it claims the day, removes the leftovers, prints nothing and keeps its tally
# for the dry run (acceptance-tests.md, AT-14.19).
class TestPruneDaily < Minitest::Test
  TWO_DAYS = 2 * 86_400

  def setup
    @state = Dir.mktmpdir("state")
    @elsewhere = Dir.mktmpdir("elsewhere")
    @stray = File.join(@state, "raw", "999.gz")
    FileUtils.mkdir_p(File.dirname(@stray))
    File.write(@stray, "x" * 5000)
  end

  def teardown
    FileUtils.rm_rf(@state)
    FileUtils.rm_rf(@elsewhere)
  end

  def test_should_remove_nothing_when_the_last_claim_is_within_the_day
    prune("--leftovers", "--daily")

    assert_path_exists @stray
  end

  def test_should_remove_a_stray_raw_output_once_the_day_is_due
    claimed_two_days_ago
    prune("--leftovers", "--daily")

    refute_path_exists @stray
  end

  def test_should_keep_the_bytes_it_removed
    bytes = File.stat(@stray).blocks * 512
    claimed_two_days_ago
    prune("--leftovers", "--daily")

    assert_equal bytes, last_tally.removed
  end

  def test_should_print_nothing
    claimed_two_days_ago
    prune("--leftovers", "--daily")

    assert_equal ["", ""], [@io.stdout.string, @io.stderr.string]
  end

  def test_should_end_the_dry_run_with_the_last_cleanup
    claimed_two_days_ago
    prune("--leftovers", "--daily")
    prune("--leftovers", "--dry-run")

    assert_match(/^Last daily cleanup: \d{4}-\d\d-\d\d \d\d:\d\d, removed 8\.0K\n\z/, @io.stdout.string)
  end

  def test_should_end_the_dry_run_with_none_yet_when_there_is_no_database
    prune("--leftovers", "--dry-run")

    assert_match(/^Last daily cleanup: none yet\n\z/, @io.stdout.string)
  end

  private

  def claimed_two_days_ago
    with_database do |db|
      db.execute("UPDATE leftover_sweeps SET claimed_at = claimed_at - ?", [TWO_DAYS])
    end
  end

  def last_tally = with_database { |db| FunCi::Persistence::LeftoverSweeps.new(db).last.tally }

  def with_database
    db = FunCi::Persistence::Database.connection(File.join(@state, "db.sqlite3"))
    FunCi::Persistence::Database.migrate!(db)
    yield db
  ensure
    db&.close
  end

  def prune(*args)
    @io = FunCi::Pipeline::Io.new(stdout: StringIO.new, stderr: StringIO.new)
    Dir.chdir(@elsewhere) { FunCi::Cli.run(["prune", *args], io: @io, db_dir: @state) }
  end
end
