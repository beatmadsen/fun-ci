# frozen_string_literal: true

# No test ends the process it runs in. A KILL that code under test aims at
# that process, or at its process group, ends the run with no test named: a
# worker of the mutation lane dies and its mutant gets no verdict, and a
# parallel run waits for ever on the worker that died. The kill is refused
# and the test that sent it fails. A process the test forked may kill itself,
# not the test.
module SelfSignalGuard
  class Refused < SecurityError; end

  # The process a test runs in, and its process group.
  OwnProcess = Data.define(:pid, :group)

  class OwnProcess
    KILL = ["KILL", Signal.list.fetch("KILL").to_s].freeze

    # Whether a kill of +target+ with +signal+, sent from a process in the group +sender+, ends this process.
    def killed_by?(signal, target, sender)
      name = signal.to_s
      return false unless KILL.include?(name.delete_prefix("-").delete_prefix("SIG"))

      group_reached = reached(target, sender, name.start_with?("-"))
      group_reached ? group_reached == group : target == pid
    end

    private

    # The process group a kill of +target+ reaches; nil when it reaches one process.
    def reached(target, sender, to_groups)
      return sender if target.zero?

      target.abs if to_groups || target.negative?
    end
  end

  module Hook
    def kill(signal, *pids)
      SelfSignalGuard.check(signal, pids)
      super
    end
  end

  module TrackTest
    def before_setup
      SelfSignalGuard.enter("#{self.class}##{name}")
      super
    end
  end

  class << self
    def install
      Process.singleton_class.prepend(Hook)
      Minitest::Test.prepend(TrackTest)
    end

    def enter(test)
      @test = test
      @own = OwnProcess.new(pid: Process.pid, group: Process.getpgrp)
    end

    def check(signal, pids)
      return unless @own && pids.any? { |pid| @own.killed_by?(signal, pid, Process.getpgrp) }

      raise Refused, "#{@test} sent KILL to the process it runs in (#{signal.inspect} to #{pids.join(", ")})"
    end
  end
end
