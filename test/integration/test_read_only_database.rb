# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/persistence/database"
require "fun_ci/persistence/read_only_database"

# The database as `fun-ci prune --leftovers --dry-run` reads it: unmigrated,
# with nothing written beside it (acceptance-tests.md, AT-14.4).
class TestReadOnlyDatabase < Minitest::Test
  def setup
    @dir = Dir.mktmpdir("state")
    @path = File.join(@dir, "db.sqlite3")
  end

  def teardown
    @reader&.close
    @writer&.close
    FileUtils.rm_rf(@dir)
  end

  def test_should_open_none_where_there_is_no_database
    assert_nil FunCi::Persistence::ReadOnlyDatabase.open(@path)
  end

  def test_should_make_no_database_where_there_is_none
    FunCi::Persistence::ReadOnlyDatabase.open(@path)

    assert_empty Dir.children(@dir)
  end

  def test_should_leave_the_folder_of_a_database_nobody_has_open_as_it_was
    open_writer.close
    before = Dir.children(@dir).sort
    @reader = FunCi::Persistence::ReadOnlyDatabase.open(@path)
    @reader.execute("SELECT count(*) FROM pipeline_runs")
    @reader.close

    assert_equal before, Dir.children(@dir).sort
  end

  def test_should_read_a_run_still_in_the_write_ahead_log
    open_writer.execute("PRAGMA wal_autocheckpoint=0")
    @writer.execute("INSERT INTO pipeline_runs (commit_hash, branch) VALUES ('abc', 'main')")
    @reader = FunCi::Persistence::ReadOnlyDatabase.open(@path)

    assert_equal [[1]], @reader.execute("SELECT count(*) FROM pipeline_runs")
  end

  def test_should_refuse_to_write_to_a_database_open_elsewhere
    open_writer.execute("PRAGMA wal_autocheckpoint=0")
    @reader = FunCi::Persistence::ReadOnlyDatabase.open(@path)

    assert_raises(SQLite3::ReadOnlyException) { @reader.execute("DELETE FROM pipeline_runs") }
  end

  def test_should_read_a_database_in_a_folder_whose_name_a_uri_would_cut
    @path = File.join(@dir, "state#1?", "db.sqlite3").tap { |path| Dir.mkdir(File.dirname(path)) }
    open_writer.close
    @reader = FunCi::Persistence::ReadOnlyDatabase.open(@path)

    assert_equal [[0]], @reader.execute("SELECT count(*) FROM pipeline_runs")
  end

  private

  def open_writer
    @writer = FunCi::Persistence::Database.connection(@path)
    FunCi::Persistence::Database.migrate!(@writer)
    @writer
  end
end
