# frozen_string_literal: true

module FunCi
  module Pipeline
    # The process leading a command's group, reaped only when its group's id
    # can't be another's by the time fun-ci aims at it. An unreaped leader,
    # zombie or not, and any living member keep the id; a reaped leader's id
    # is free once its members are gone, and the kernel may hand it out
    # again. So it is reaped either as it ends, by the thread that read its
    # output to the end, with the group's end following at once, or, once
    # claimed for an overrun, by the caller after the group has been killed.
    # Ruby can't wait for a process without reaping it (no waitid), so the
    # reading thread asks every POLL_SECONDS, under the lock a claim takes.
    class Leader
      POLL_SECONDS = 0.01
      OVERRUN = :overrun

      attr_reader :pid

      # wait: Process.waitpid2's (pid, flags) => [pid, status], or nil while it runs.
      def initialize(pid, wait: Process.method(:waitpid2))
        @pid = pid
        @wait = wait
        @lock = Mutex.new
        @state = nil
      end

      # Its status, once it has ended and been reaped here; nil once it was
      # claimed for an overrun first.
      def ended
        loop do
          state = @lock.synchronize { @state || reaped(Process::WNOHANG) }
          return answer(state) if state

          sleep(POLL_SECONDS)
        end
      end

      # Claims it for an overrun, after which it is the caller's to reap
      # (#reap): nil, or its status if it had ended and been reaped already.
      def claim_overrun
        @lock.synchronize do
          return answer(@state) if @state

          @state = OVERRUN
          nil
        end
      end

      # Waits for it to end and reaps it, once its group has been killed: its status.
      def reap = @lock.synchronize { @state.nil? || @state == OVERRUN ? reaped(0) : @state }

      private

      def answer(state) = state == OVERRUN ? nil : state

      def reaped(flags)
        _, status = @wait.call(@pid, flags)
        @state = status
      end
    end
  end
end
