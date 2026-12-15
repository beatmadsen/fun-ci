# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/checkout_rows_kit"
require "fun_ci/leftovers/kinds/free_pages"
require "fun_ci/leftovers/machine"

# The database file gives back its free pages once a quarter of it is free
# and no run or job is active (acceptance-tests.md, AT-14.18).
class TestFreePages < Minitest::Test
  include CheckoutRowsKit

  def setup = open_database
  def teardown = close_database

  def test_should_list_the_database_file_once_a_quarter_of_it_is_free
    fill_and_free(keep: 5)

    assert_equal [File.join(@dir, "db.sqlite3")], leftovers.map(&:path)
  end

  def test_should_list_the_database_under_the_state_folder_as_given_when_that_is_a_link
    fill_and_free(keep: 5)
    link, db = open_through_a_link

    assert_equal [File.join(link, "db.sqlite3")], kind(db, state: link).leftovers.map(&:path)
  end

  def test_should_count_the_free_pages_in_bytes
    fill_and_free(keep: 5)
    free = @db.get_first_value("PRAGMA freelist_count")

    assert_equal free * @db.get_first_value("PRAGMA page_size"), leftovers.first.bytes
  end

  def test_should_say_how_many_pages_are_free
    fill_and_free(keep: 5)
    total = @db.get_first_value("PRAGMA page_count")

    assert_equal "#{@db.get_first_value("PRAGMA freelist_count")} of #{total} pages free", leftovers.first.reason
  end

  def test_should_not_list_a_database_with_less_than_a_quarter_free
    fill_and_free(keep: 295)

    assert_empty leftovers
  end

  def test_should_not_list_the_database_while_a_run_is_unfinished
    fill_and_free(keep: 5)
    add_run(GONE, status: "running")

    assert_empty leftovers
  end

  def test_should_not_list_the_database_while_a_job_run_is_unfinished
    fill_and_free(keep: 5)
    add_job_run(GONE, status: "running")

    assert_empty leftovers
  end

  # The dry run reads a database as fun-ci 2.5 left it, without pipeline_runs.slot_order.
  def test_should_list_the_database_of_a_fun_ci_before_the_order_of_slot_takes
    @db.execute("ALTER TABLE pipeline_runs DROP COLUMN slot_order")
    fill_and_free(keep: 5)

    assert_equal 1, leftovers.size
  end

  def test_should_list_nothing_without_a_database
    assert_empty kind(nil).leftovers
  end

  def test_should_shrink_the_file
    fill_and_free(keep: 5)
    listed = leftovers.first
    before = File.size(listed.path)

    kind.remove(listed)

    assert_operator File.size(listed.path), :<, before / 2
  end

  def test_should_leave_the_file_while_a_run_is_unfinished
    fill_and_free(keep: 5)
    listed = leftovers.first
    add_run(GONE, status: "scheduled")

    assert_equal [:in_use, true], [kind.remove(listed), @db.get_first_value("PRAGMA freelist_count").positive?]
  end

  private

  # 300 stages with a long output each, then all but `keep` deleted, and a checkpoint.
  def fill_and_free(keep:)
    @db.transaction do
      300.times { @db.execute("INSERT INTO stage_jobs (stage, output_tail) VALUES ('fast', ?)", ["x" * 3000]) }
    end
    @db.execute("DELETE FROM stage_jobs WHERE id > ?", [keep])
    @db.execute("PRAGMA wal_checkpoint(TRUNCATE)")
  end

  def leftovers = kind.leftovers

  def kind(db = @db, state: @dir)
    machine = FunCi::Leftovers::Machine.new(state_dir: state, db: db, now: NOW)
    FunCi::Leftovers::Kinds::FreePages.new(machine)
  end
end
