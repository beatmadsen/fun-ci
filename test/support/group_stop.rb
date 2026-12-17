# frozen_string_literal: true

# Stops a process group for good, as ps sees it rather than as one signal
# leaves it: on macOS one kill(KILL, -group) misses the child born in a fork
# it caught in progress (ForkingShell). Each round kills the group, which
# takes any member born since, then each live member ps lists, by its pid,
# until the group's kill finds nothing or ps lists no live member; the ps
# between rounds lets a member caught mid-fork run on and die. It uses
# nothing in lib/, whose kills a mutant may break, as the guards that use it
# must not.
module GroupStop
  # Rounds before giving up, each a ps: seconds on a starved machine.
  ROUNDS = 200

  # The group still had live members after every round.
  class LeftAlive < StandardError; end

  # kill: what sends a signal, as Process.kill does. Never the caller's own group.
  def self.stop(group, kill: Process.method(:kill))
    ROUNDS.times do
      return unless killed?(kill, -group)

      members = live_members(group)
      return if members.empty?

      members.each { |pid| killed?(kill, pid) }
    end
    raise LeftAlive, "process group #{group} still has live members after #{ROUNDS} rounds of KILL"
  end

  # Whether KILL reached `target`: ESRCH is gone, and on macOS EPERM a group of only zombies.
  def self.killed?(kill, target)
    kill.call("KILL", target)
    true
  rescue Errno::ESRCH, Errno::EPERM
    false
  end

  # The pids ps lists in `group`, neither zombies nor exiting.
  def self.live_members(group)
    rows = `ps -A -o pid= -o pgid= -o stat=`.lines.map(&:split)
    rows.select { |_, pgid, stat| pgid.to_i == group && live?(stat) }.map { |pid, _, _| pid.to_i }
  end

  # Z: a zombie; E: on macOS, exiting.
  def self.live?(stat) = !stat.start_with?("Z") && !stat.include?("E")
  private_class_method :killed?, :live_members, :live?
end
