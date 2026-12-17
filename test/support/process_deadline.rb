# frozen_string_literal: true

require_relative "group_stop"

# Makes a test's wait on real processes end, and leaves nothing running when
# it fails. If the block raises, or has not returned within SECONDS, every
# child of the test process is killed with its process group before the
# test fails. Without this, a mutant that loses a kill, a gate or a pipe
# close, or breaks the code after the stage has started, leaves the stage
# running in a process group of its own; a hang also runs on until the
# mutation lane's cap kills the test process. The children are found by
# asking ps, not the code under test, which a mutant may have stopped from
# reporting them.
#
# The deadline is generous in the gate, whose parallel workers make real
# processes several times slower, and short in the serial mutation lane,
# which must fail a hang inside mutineer's 10 s cap per mutant. There, once a
# wait has hung, the code under test is broken, and every later wait in the
# same process fails at once, stopping what the test started: otherwise each
# test would hang in turn until that cap, which covers all of a mutant's
# tests together, cut one off mid-wait.
module ProcessDeadline
  MUTATING = !ENV["MUTATION_TESTING"].nil?
  SECONDS = MUTATING ? 5 : 30

  # The ps that lists the rows, as its row reads.
  LISTING = /\A\d+ \S+\s+\S+ ps -A /

  class << self
    attr_accessor :hung

    # The rows of a table that run for the process `pid`: its children and the
    # members of their groups, but not the ps that lists them.
    def running(rows, pid)
      groups = rows.select { |_, parent| parent == pid }.map(&:first)
      rows.select { |_, parent, group, _| parent == pid || groups.include?(group) }.map(&:last).grep_v(LISTING)
    end
  end

  def within_deadline(&)
    refuse if ProcessDeadline.hung
    worker = Thread.new(&).tap { |thread| thread.report_on_exception = false }
    return worker.value if worker.join(SECONDS)

    give_up
  rescue StandardError
    stop_children
    raise
  end

  private

  def refuse
    stop_children
    flunk "an earlier wait on a process hung, so this one is not waited on"
  end

  # Names what was still running, each child and its group, before stopping it.
  def give_up
    ProcessDeadline.hung = MUTATING
    running = still_running
    stop_children
    flunk "still waiting on a process after #{SECONDS} s; running: #{running.join("; ")}"
  end

  def stop_children = children.each { |pid, group| stop_child(pid, group) }

  # [pid, process group] of each child.
  def children = table.select { |_, parent| parent == Process.pid }.map { |pid, _, group| [pid, group] }

  # [pid, ppid, pgid, "pid stat elapsed command"] of every process.
  def table
    `ps -A -o pid= -o ppid= -o pgid= -o stat= -o etime= -o command=`.lines.map do |line|
      pid, ppid, pgid, rest = line.strip.split(" ", 4)
      [pid.to_i, ppid.to_i, pgid.to_i, "#{pid} #{rest}"]
    end
  end

  def still_running = ProcessDeadline.running(table, Process.pid)

  # A child leading a group of its own goes with it (GroupStop); any other
  # is killed alone; one already gone, such as the ps that listed it, needs nothing.
  def stop_child(pid, group)
    return GroupStop.stop(pid) if group == pid

    kill_alone(pid)
  end

  def kill_alone(pid)
    Process.kill("KILL", pid)
  rescue Errno::ESRCH
    nil
  end
end
