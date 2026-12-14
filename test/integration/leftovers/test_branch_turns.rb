# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/leftovers/kinds/branch_turns"
require "fun_ci/leftovers/machine"
require "fun_ci/persistence/database"
require "digest"

# A branch's turn files, `slow/<16 hex>.lock` and its queue folder, are a
# leftover once nobody holds them and the branch has had no slow suite for a
# day (acceptance-tests.md, AT-14.5).
class TestBranchTurns < Minitest::Test
  NOW = Time.new(2026, 12, 14, 12, 0, 0)
  TWO_DAYS_AGO = NOW - (2 * 86_400)
  AN_HOUR_AGO = NOW - 3600
  TICKET = "00000000000000000007-00000000000000000042.lock"
  WAITING = FunCi::Pipeline::TurnTicket.new(place: 7, id: 43)

  def setup
    @state = Dir.mktmpdir("state")
    @queue = File.join(@state, "projects", "app-0123456789ab", "slow", "0123456789abcdef")
    FileUtils.mkdir_p(@queue)
    FileUtils.touch("#{@queue}.lock")
  end

  def teardown
    @db&.close
    FileUtils.rm_rf(@state)
  end

  def test_should_list_turn_files_free_and_unchanged_for_a_day
    last_used(TWO_DAYS_AGO)

    assert_equal [@queue], leftovers.map(&:path)
  end

  def test_should_not_list_turn_files_whose_lock_someone_holds
    last_used(TWO_DAYS_AGO)

    File.open("#{@queue}.lock") do |lock|
      lock.flock(File::LOCK_EX)
      assert_empty leftovers
    end
  end

  def test_should_not_list_turn_files_whose_ticket_a_waiting_slow_suite_holds
    File.open(File.join(@queue, TICKET), "w") do |ticket|
      ticket.flock(File::LOCK_EX)
      last_used(TWO_DAYS_AGO)
      assert_empty leftovers
    end
  end

  def test_should_not_list_turn_files_unchanged_for_exactly_a_day
    last_used(NOW - 86_400)

    assert_empty leftovers
  end

  def test_should_not_list_turn_files_a_slow_suite_used_within_the_day
    last_used(TWO_DAYS_AGO)
    File.utime(AN_HOUR_AGO, AN_HOUR_AGO, @queue)

    assert_empty leftovers
  end

  def test_should_list_a_lock_left_without_its_queue
    FileUtils.rm_rf(@queue)
    File.utime(TWO_DAYS_AGO, TWO_DAYS_AGO, "#{@queue}.lock")

    assert_equal [@queue], leftovers.map(&:path)
  end

  def test_should_say_since_when_the_branch_has_had_no_slow_suite
    last_used(TWO_DAYS_AGO)

    assert_equal "turn files of an unknown branch, no slow suite since 2026-12-12", leftovers.first.reason
  end

  def test_should_name_the_branch_a_run_names
    @queue = File.join(File.dirname(@queue), Digest::SHA256.hexdigest("feature/x")[0, 16])
    FileUtils.mkdir_p(@queue)
    last_used(TWO_DAYS_AGO)
    record_a_run_on("feature/x")

    assert_includes leftovers.map(&:reason), "turn files of branch feature/x, no slow suite since 2026-12-12"
  end

  def test_should_count_the_lock_and_the_queue_s_tickets_in_its_size
    File.write("#{@queue}.lock", "x" * 20_000)
    File.write(File.join(@queue, TICKET), "x" * 20_000)
    last_used(TWO_DAYS_AGO)

    assert_operator leftovers.first.bytes, :>=, 40_000
  end

  def test_should_not_list_a_slow_folder_outside_a_project_folder
    stray = File.join(@state, "projects", "notes", "slow", "0123456789abcdef")
    FileUtils.mkdir_p(stray)
    File.utime(TWO_DAYS_AGO, TWO_DAYS_AGO, stray)
    File.utime(AN_HOUR_AGO, AN_HOUR_AGO, @queue)

    assert_empty leftovers
  end

  def test_should_remove_an_idle_branch_s_turn_files
    last_used(TWO_DAYS_AGO)
    kind.remove(leftovers.first)

    assert_empty Dir.children(File.dirname(@queue))
  end

  def test_should_keep_the_lock_while_a_ticket_taken_after_the_listing_is_held
    last_used(TWO_DAYS_AGO)
    leftover = leftovers.first
    outcome = FunCi::Pipeline::TurnQueue.new(@queue).holding(WAITING) { [kind.remove(leftover), turn_files] }

    assert_equal [:in_use, [@queue, "#{@queue}.lock", File.join(@queue, WAITING.name)]], outcome
  end

  # Another prune, say, removed them between the listing and the removal.
  def test_should_answer_removed_for_turn_files_gone_since_the_listing
    last_used(TWO_DAYS_AGO)
    leftover = leftovers.first
    FileUtils.rm_rf([@queue, "#{@queue}.lock"])

    assert_equal :removed, kind.remove(leftover)
  end

  private

  def last_used(time)
    FileUtils.touch("#{@queue}.lock")
    File.utime(time, time, @queue, "#{@queue}.lock")
  end

  def record_a_run_on(branch)
    @db = FunCi::Persistence::Database.connection(File.join(@state, "db.sqlite3"))
    FunCi::Persistence::Database.migrate!(@db)
    @db.execute("INSERT INTO pipeline_runs (commit_hash, branch) VALUES ('abc', ?)", [branch])
  end

  def leftovers = kind.leftovers
  def turn_files = Dir.glob(["#{@queue}{,.lock}", "#{@queue}/*"])

  def kind
    machine = FunCi::Leftovers::Machine.new(state_dir: @state, db: @db, now: NOW)
    FunCi::Leftovers::Kinds::BranchTurns.new(machine)
  end
end
