# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/pipeline/run_canceller"
require "fun_ci/evidence/process_table"
require_relative "../support/recording_killer"

# Stopping every process of a run: its own Ruby processes first, so none of
# them can record the run as failed once its stages die, then each stage's
# process group, killed again while a member lives. Only a run that is still
# alive is stopped: the pids a dead run recorded may belong to other
# processes by now.
class TestRunCanceller < Minitest::Test
  RECORDED_AT = Time.at(1_800_000_000)
  IN_SLOT = FunCi::Persistence::SlotLiveness.new(lock: "/slot-0.lock")
  WAITING = FunCi::Persistence::TriggerLiveness.new(trigger_pid: 100, created_at: RECORDED_AT)
  RUN = FunCi::Persistence::ActiveRun.new(id: 7, commit_hash: "abc1234", processes: [100, 200],
                                          stage_groups: [300, 400], liveness: IN_SLOT)
  ALL = [["KILL", 100], ["KILL", 200], ["KILL", -300], ["KILL", -400]].freeze

  def test_should_kill_the_run_s_processes_then_each_stage_s_process_group
    assert_equal ALL, signals_sent(RUN)
  end

  # A member forking as the KILL arrives leaves a child the signal missed:
  # measured, one KILL left a member alive in 38 of 40 groups that forked.
  def test_should_kill_a_stage_s_group_again_while_a_member_lives
    assert_equal [*ALL, ["KILL", -300]], signals_sent(RUN, killer: RecordingKiller.new(living: [-300]))
  end

  def test_should_carry_on_past_a_process_that_is_already_gone
    gone = RecordingKiller.new(answers: { 100 => Errno::ESRCH, -300 => Errno::ESRCH })

    assert_equal ALL, signals_sent(RUN, killer: gone)
  end

  # On macOS a group left with only zombies, such as a stage's leader not yet reaped, answers EPERM.
  def test_should_carry_on_past_a_group_left_with_only_zombies
    assert_equal ALL, signals_sent(RUN, killer: RecordingKiller.new(answers: { -300 => Errno::EPERM }))
  end

  def test_should_send_nothing_to_a_run_whose_slot_nobody_holds
    assert_empty signals_sent(RUN, alive: ->(_lock) { false })
  end

  def test_should_stop_a_run_still_waiting_for_a_slot_whose_trigger_started_before_it
    trigger = FunCi::Evidence::ProcessTable::Row.new(pid: 100, ppid: 1, pgid: 100, seconds: 60, command: "ruby")

    assert_equal [["KILL", 100]], signals_sent(RUN.with(processes: [100], stage_groups: [], liveness: WAITING),
                                               alive: ->(_lock) { false }, table: -> { [trigger] })
  end

  # A stage's child that left the group, as Playwright's web server does, read before any kill.
  def test_should_kill_last_what_a_stage_started_that_left_its_group
    detached = [row(300, 1, 300), row(320, 300, 320)]

    assert_equal [*ALL, ["KILL", -320]], signals_sent(RUN, table: -> { detached })
  end

  def test_should_read_the_process_table_before_it_kills_anything
    killer = RecordingKiller.new
    sent_at_reads = []
    canceller = FunCi::Pipeline::RunCanceller.new(killer: killer, slot_held: ->(_lock) { true },
                                                  process_table: -> { (sent_at_reads << killer.sent.size) && [] })
    canceller.stop(RUN)

    assert_equal 0, sent_at_reads.first
  end

  def test_should_read_the_process_table_once_for_a_run_without_a_slot
    reads = []
    trigger = row(100, 1, 100)
    FunCi::Pipeline::RunCanceller.new(killer: RecordingKiller.new, process_table: -> { (reads << :read) && [trigger] },
                                      clock: -> { RECORDED_AT }).stop(RUN.with(liveness: WAITING))

    assert_equal [:read], reads
  end

  # On a machine short of CPU a `ps` can take seconds.
  def test_should_leave_the_process_table_unread_for_a_run_in_its_slot_with_no_stage_started
    reads = []
    canceller(RecordingKiller.new, ->(_lock) { true }, -> { (reads << :read) && [] }).stop(RUN.with(stage_groups: []))

    assert_empty reads
  end

  def test_should_never_signal_its_own_process
    assert_equal [["KILL", 200]], signals_sent(RUN.with(processes: [Process.pid, 200], stage_groups: []))
  end

  private

  def signals_sent(run, killer: RecordingKiller.new, alive: ->(_lock) { true }, table: -> { [] })
    canceller(killer, alive, table).stop(run)
    killer.sent
  end

  def canceller(killer, slot_held, table)
    FunCi::Pipeline::RunCanceller.new(killer: killer, slot_held: slot_held, process_table: table,
                                      clock: -> { RECORDED_AT + 30 })
  end

  def row(pid, ppid, pgid)
    FunCi::Evidence::ProcessTable::Row.new(pid: pid, ppid: ppid, pgid: pgid, seconds: 1, command: "x")
  end
end
