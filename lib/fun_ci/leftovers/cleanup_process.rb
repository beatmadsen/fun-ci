# frozen_string_literal: true

require_relative "../pipeline/group_kill"

module FunCi
  module Leftovers
    # The daily cleanup's process, as DailyStart starts, waits for and stops
    # it: in a group of its own, its streams on /dev/null. A cleanup still
    # running at the limit is left unreaped until its group has been killed,
    # so the group's id can't be another's by then.
    class CleanupProcess
      POLL_SECONDS = 0.1

      def spawn(command) = Process.spawn(*command, pgroup: true, in: File::NULL, out: File::NULL, err: File::NULL)

      # Whether it ended within `seconds`, reaped if it did.
      def ended_within?(pid, seconds)
        deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + seconds
        loop do
          reaped = Process.waitpid(pid, Process::WNOHANG)
          return true if reaped
          return false if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline

          sleep(POLL_SECONDS)
        end
      end

      def kill_group(pid)
        Pipeline::GroupKill.kill(pid, [])
        Process.wait(pid)
      end
    end
  end
end
