# frozen_string_literal: true

module FunCi
  module Pipeline
    # Kills a process group and what left it (ProcessTree): TERM, then KILL.
    # A member forking as the KILL arrives leaves a child in the group that
    # the signal missed, so the group is killed again while any member lives.
    # The forking member dies only once it runs again, and on a starved
    # machine ten rounds back to back ended first, so a round waits PAUSE
    # after its kill, for at most ROUNDS rounds, since a mutant may stop the
    # group ever going: ten seconds of pauses.
    module GroupKill
      ROUNDS = 1000
      PAUSE = 0.01

      # escaped: further targets, -pgid for a group, pid for a process; pause: Kernel#sleep's.
      def self.kill(pid, escaped, signal: Process.method(:kill), pause: Kernel.method(:sleep))
        %w[TERM KILL].product([-pid, *escaped]).each { |name, target| send_to(signal, name, target) }
        until_gone(pid, signal: signal, pause: pause)
      end

      # Kills the group again, PAUSE after PAUSE, while a member lives, for at most ROUNDS rounds.
      def self.until_gone(pid, signal: Process.method(:kill), pause: Kernel.method(:sleep))
        ROUNDS.times do
          return unless lives?(pid, signal)

          send_to(signal, "KILL", -pid)
          pause.call(PAUSE)
        end
      end

      # On macOS a group left with only zombies answers EPERM, not ESRCH.
      def self.lives?(pid, signal)
        signal.call(0, -pid)
        true
      rescue Errno::ESRCH, Errno::EPERM
        false
      end

      def self.send_to(signal, name, target)
        signal.call(name, target)
      rescue Errno::ESRCH, Errno::EPERM
        # Gone already.
      end
      private_class_method :lives?, :send_to
    end
  end
end
