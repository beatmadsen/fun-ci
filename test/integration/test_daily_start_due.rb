# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/leftovers/daily_start"

# DailyStart reads whether the daily cleanup is due from the database at the
# run's path (acceptance-tests.md, AT-14.19), closing it before it spawns.
class TestDailyStartDue < Minitest::Test
  include DatabaseTestSetup

  def setup = setup_test_db
  def teardown = teardown_test_db

  def test_should_read_a_cleanup_due_from_the_database_at_the_path
    @db.execute("UPDATE leftover_sweeps SET claimed_at = claimed_at - ?", [2 * 86_400])

    assert FunCi::Leftovers::DailyStart.due?(@db.filename("main"))
  end
end
