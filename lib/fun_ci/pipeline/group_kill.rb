# frozen_string_literal: true

module FunCi
  module Pipeline
    # Kills a process group and what left it (ProcessTree): TERM, then KILL.
    # A member forking as the KILL arrives leaves a child in the group that
    # the signal missed, so the group is killed again while any member lives,
    # as patiently as the platform needs (Patience).
    module GroupKill
      # How a group that still lives is killed again: at most `rounds` times,
      # each kill followed by `sleeper` called with `pause` seconds. On macOS
      # the forking member dies only once it runs again, and on a starved
      # machine ten rounds back to back ended first, so there a round waits
      # 10 ms, for at most ten seconds, since a mutant may stop the group
      # ever going. Linux closes the race in fork, and its probe counts a
      # group whose only member is an unreaped zombie, as a leader is at an
      # overrun, as living, so there the rounds go back to back, ten at most.
      Patience = Data.define(:rounds, :pause, :sleeper)

      class Patience
        MACOS = new(rounds: 1000, pause: 0.01, sleeper: Kernel.method(:sleep))
        OTHER = new(rounds: 10, pause: 0, sleeper: Kernel.method(:sleep))

        # platform: as RUBY_PLATFORM names it.
        def self.for(platform) = platform.include?("darwin") ? MACOS : OTHER

        def rest = sleeper.call(pause)
      end

      # escaped: further targets, -pgid for a group, pid for a process.
      def self.kill(pid, escaped, signal: Process.method(:kill), patience: Patience.for(RUBY_PLATFORM))
        %w[TERM KILL].product([-pid, *escaped]).each { |name, target| send_to(signal, name, target) }
        until_gone(pid, signal: signal, patience: patience)
      end

      # Kills the group again, as patiently as `patience` says, while a member lives.
      def self.until_gone(pid, signal: Process.method(:kill), patience: Patience.for(RUBY_PLATFORM))
        patience.rounds.times do
          return unless lives?(pid, signal)

          send_to(signal, "KILL", -pid)
          patience.rest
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
