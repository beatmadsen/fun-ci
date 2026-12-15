# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/persistence/database"
require "fun_ci/persistence/leftover_sweeps"

# When the daily cleanup last ran, claimed once a day for the machine, and how
# it went (acceptance-tests.md, AT-14.19).
class TestLeftoverSweeps < Minitest::Test
  include DatabaseTestSetup

  DAY = 86_400
  TALLY = FunCi::Persistence::LeftoverSweeps::Tally.new(removed: 4096, errors: 1, error: "Couldn't remove raw/7.gz")

  def setup
    setup_test_db
    @sweeps = FunCi::Persistence::LeftoverSweeps.new(@db)
    @a_day_on = Time.now + DAY
  end

  def teardown = teardown_test_db

  def test_should_not_be_due_once_freshly_migrated
    refute @sweeps.due?(Time.now)
  end

  def test_should_be_due_a_day_after_the_migration
    assert @sweeps.due?(Time.now + DAY + 1)
  end

  def test_should_be_due_exactly_a_day_after_the_last_claim
    @sweeps.claim(@a_day_on)

    assert @sweeps.due?(@a_day_on + DAY)
  end

  def test_should_let_one_of_two_connections_claiming_at_once_claim_the_day
    other = FunCi::Persistence::Database.connection(@db.filename("main"))
    claims = [@sweeps, FunCi::Persistence::LeftoverSweeps.new(other)].map { |sweeps| sweeps.claim(@a_day_on) }

    assert_equal [@a_day_on, nil], claims
  ensure
    other&.close
  end

  def test_should_read_no_last_cleanup_before_the_first_claim
    assert_nil @sweeps.last
  end

  # The dry run reads a database as it finds it, unmigrated.
  def test_should_read_no_last_cleanup_from_a_database_without_its_table
    @db.execute("DROP TABLE leftover_sweeps")

    assert_nil @sweeps.last
  end

  def test_should_read_a_claimed_cleanup_as_not_finished
    @sweeps.claim(@a_day_on)

    assert_equal [@a_day_on.to_i, nil], [@sweeps.last.claimed_at.to_i, @sweeps.last.tally]
  end

  def test_should_read_back_the_tally_of_the_last_cleanup
    @sweeps.claim(Time.now + DAY)
    @sweeps.finish(TALLY, at: Time.now + DAY + 5)

    assert_equal TALLY, @sweeps.last.tally
  end
end
