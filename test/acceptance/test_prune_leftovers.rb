# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/cli"
require "fun_ci/pipeline/worktrees"
require "stringio"

# `fun-ci prune --leftovers` removes each leftover the dry run lists, and
# nothing else (acceptance-tests.md, AT-14.9).
class TestPruneLeftovers < Minitest::Test
  FOLDER = "projects/#{FunCi::Pipeline::Worktrees.folder_name("/code/app/.git")}".freeze
  TURNS = "#{FOLDER}/slow/0123456789abcdef".freeze
  TWO_DAYS_AGO = Time.now - (2 * 86_400)

  def setup
    @state = Dir.mktmpdir("state")
    @elsewhere = Dir.mktmpdir("elsewhere")
  end

  def teardown
    FileUtils.rm_rf(@state)
    FileUtils.rm_rf(@elsewhere)
  end

  def test_should_remove_an_idle_branch_s_turn_files
    leave_idle_turn_files
    prune

    assert_empty Dir.children(File.join(@state, FOLDER, "slow"))
  end

  # A project may link its sibling repositories beside the slots, so that
  # `../thinker` resolves from a worktree.
  def test_should_leave_a_link_beside_the_slots
    leave_idle_turn_files
    link = File.join(@state, FOLDER, "worktrees", "thinker")
    FileUtils.mkdir_p(File.dirname(link))
    File.symlink(@elsewhere, link)
    prune

    assert File.symlink?(link)
  end

  def test_should_end_with_the_total_removed
    leave_idle_turn_files
    prune

    assert_match(/^Total removed: \d+(\.\d)?[BKMG]\n\z/, @io.stdout.string)
  end

  def test_should_make_the_state_folder_when_there_is_none
    assert_equal 0, prune(File.join(@state, "fresh"))
  end

  def test_should_exit_1_when_the_database_can_t_be_opened
    FileUtils.mkdir_p(File.join(@state, "db.sqlite3"))

    assert_equal 1, prune
  end

  private

  def leave_idle_turn_files
    queue = File.join(@state, TURNS)
    FileUtils.mkdir_p(queue)
    FileUtils.touch("#{queue}.lock")
    File.utime(TWO_DAYS_AGO, TWO_DAYS_AGO, queue, "#{queue}.lock")
  end

  def prune(state = @state)
    @io = FunCi::Pipeline::Io.new(stdout: StringIO.new, stderr: StringIO.new)
    Dir.chdir(@elsewhere) { FunCi::Cli.run(%w[prune --leftovers], io: @io, db_dir: state) }
  end
end
