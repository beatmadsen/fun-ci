# frozen_string_literal: true

module FunCi
  module Evidence
    # How an extractor command, leading a process group of its own, comes to
    # an end: waited for until its budget runs out, then its group killed at once,
    # whether it ended or the time ran out, but not what started a session
    # of its own (AT-14.8); then its stdout read on for the drain. The waiter
    # reaps the command as it ends, which frees the group's id once its
    # members are gone, so the kill follows as soon as the wait for it
    # returns, with no wait of its own between; what a member would have
    # printed during the drain is lost with it. Its
    # reading's stop (past the limit) kills the group only until then: a
    # process in a session of its own may still print during the drain,
    # when the id may be another's.
    class CommandEnd
      Ended = Data.define(:status, :stdout, :out_of_time)

      # waiter: what waits for the command (a Process.detach thread, whose
      # #pid is the command's); kill: kills a process group, given its leader's pid.
      def initialize(waiter, kill)
        @waiter = waiter
        @kill = kill
        @lock = Mutex.new
        @ended = false
      end

      # reading: the command's CommandReading; budget: answers, given the
      # waiter, whether the command ended in time; drain: seconds to read on once it ends.
      def await(reading, budget, drain)
        out_of_time = !budget.call(@waiter)
        end_group
        status = @waiter.value
        Ended.new(status: status, stdout: reading.finish(drain), out_of_time: out_of_time)
      end

      # Kills the group unless it has ended already: what reading past the limit asks for.
      def stop = @lock.synchronize { @ended || @kill.call(@waiter.pid) }

      private

      def end_group
        @lock.synchronize do
          @kill.call(@waiter.pid)
          @ended = true
        end
      end
    end
  end
end
