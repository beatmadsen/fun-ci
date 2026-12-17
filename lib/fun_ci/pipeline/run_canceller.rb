# frozen_string_literal: true

require_relative "../persistence/active_runs"
require_relative "../persistence/active_jobs"
require_relative "../persistence/run_status"
require_relative "dead_triggers"
require_relative "../persistence/unfinished_runs"
require_relative "../persistence/write_trouble"
require_relative "slot_lock"
require_relative "process_tree"
require_relative "group_kill"
require_relative "../evidence/process_table"

module FunCi
  module Pipeline
    # Stops every process of a run. The run's own processes go first, so none
    # of them records the run as failed once its stages die; then each stage's
    # process group, and last what a stage started that left its group
    # (ProcessTree). Then each stage's group is killed again while a member
    # lives (GroupKill): with the run's processes dead, nothing else ends a
    # child born as the KILL arrived. A run whose slot nobody holds any more, or that holds no
    # slot and whose trigger's pid ps lists as another process or not at all,
    # has died already, and the pids it recorded may belong to other
    # processes now, so it is left alone; so is this process.
    class RunCanceller
      # process_table: what ps lists now, as Evidence::ProcessTable rows; clock: the time now.
      def initialize(killer: Process.method(:kill), slot_held: SlotLock.method(:held?),
                     process_table: Evidence::ProcessTable.method(:now), clock: -> { Time.now })
        @killer = killer
        @slot_held = slot_held
        @process_table = process_table
        @clock = clock
      end

      # Stops the run and records it, and its unfinished stages, cancelled.
      def cancel(db, run)
        stop(run) && stop_late_stages(db, run)
        Persistence::ActiveRuns.cancelled(db, run)
      end

      # Records failed each slow stage whose forked process is gone without
      # having recorded its result (acceptance-tests.md, AT-8.3), and settles
      # its run; and each unfinished stage of a run whose trigger is gone
      # (AT-14.7).
      def record_dead(db)
        record_dead_slow_suites(db)
        unfinished = Persistence::UnfinishedRuns.with_trigger(db)
        triggers = DeadTriggers.new(alive: method(:exists?), process_table: @process_table)
        triggers.among(unfinished, Time.now).each { |run| Persistence::UnfinishedRuns.died(db, run) }
      rescue SQLite3::BusyException, *Persistence::WriteTrouble::UNWRITABLE
        # The next poll looks again.
      end

      # Stops a daily or weekly job's processes and records it cancelled,
      # unless it has finished meanwhile; a group its runner recorded while
      # this looked is stopped once the runner is dead, as a run's late stages are.
      def cancel_job(db, id)
        Persistence::ActiveJobs.with_id(db, id).each do |job|
          stop(job)
          Persistence::ActiveJobs.with_id(db, id).each { |now| kill_late(job, now) }
          Persistence::ActiveJobs.cancelled(db, id)
        end
      end

      # Records failed each daily or weekly job still running whose lock
      # nobody holds: its process is gone (acceptance-tests.md, AT-13.6).
      def record_dead_jobs(db)
        Persistence::ActiveJobs.running(db).filter_map { |id, lock| id unless @slot_held.call(lock) }
                               .each { |id| Persistence::ActiveJobs.died(db, id) }
      rescue SQLite3::BusyException, *Persistence::WriteTrouble::UNWRITABLE
        # The next poll looks again.
      end

      # Between the rows read here and the kill, an id can still change hands:
      # a gap of milliseconds that no check closes.
      def stop(run)
        rows = nil
        table = -> { rows ||= @process_table.call }
        return unless alive?(run, table)

        targets(run, table).each { |pid| kill(pid) }
        run.stage_groups.each { |group| GroupKill.until_gone(group, signal: @killer) }
      end

      private

      # The run's processes but this one, each stage's group, and what a stage started that left its group.
      def targets(run, table) = run.processes - [Process.pid] + run.stage_groups.map(&:-@) + escaped(run, table)

      def record_dead_slow_suites(db)
        Persistence::ActiveRuns.slow_suites(db).reject { |_, _, pid| exists?(pid) }.each do |job_id, run_id, _|
          Persistence::ActiveRuns.stage_died(db, job_id)
          Persistence::RunStatus.settle(db, run_id)
        end
      end

      def escaped(run, table)
        return [] if run.stage_groups.empty?

        ProcessTree.escaped(run.stage_groups, table.call)
      end

      # A stage its process started after `run` was read. A run's process
      # records a stage's group before it lets the stage start, so once those
      # processes are dead, looking again finds every stage they started.
      def stop_late_stages(db, run)
        (Persistence::ActiveRuns.groups(db, run.id) - run.stage_groups).each { |group| kill_group(group) }
      end

      # The groups recorded since `before` was read.
      def kill_late(before, now) = (now.stage_groups - before.stage_groups).each { |group| kill_group(group) }

      def alive?(run, table)
        case run.liveness
        in Persistence::SlotLiveness(lock:) then @slot_held.call(lock)
        in Persistence::SlotPassedOn then false
        in Persistence::TriggerLiveness => trigger then DeadTriggers.own?(trigger, table.call, @clock.call)
        in Persistence::TakenAlive then true
        end
      end

      # Whether a process with this pid exists; one this user may not signal does.
      def exists?(pid)
        @killer.call(0, pid)
        true
      rescue Errno::ESRCH
        false
      rescue Errno::EPERM
        true
      end

      def kill_group(group)
        kill(-group)
        GroupKill.until_gone(group, signal: @killer)
      end

      def kill(pid)
        @killer.call("KILL", pid)
      rescue Errno::ESRCH, Errno::EPERM
        # Gone already, or (EPERM on macOS) a group with only zombies left.
      end
    end
  end
end
