# frozen_string_literal: true

require_relative "gate"
require_relative "git_environment"

module FunCi
  module Pipeline
    # Starts a command in a process group of its own, held at its gate
    # (GATED) until the caller has its pid, what it prints going to `writer`.
    module GatedSpawn
      # The command waits on fd 9 until the caller has been told its pid, so a
      # cancel that reads the recorded pid can never miss a stage that has
      # started; exec keeps the pid and the process group. If the caller dies
      # first, the pipe closes and the command never runs.
      GATED = "read _ <&9 || exit 125; exec 9<&-; exec %s"

      # Yields the pid (told) before the command runs, and answers it. A
      # command whose pid the caller failed to take never runs and is reaped
      # (Gate#pass), and one that couldn't be started leaves no pipe open.
      def self.start(cmd, writer, launch, &told)
        gate = Gate.create
        pid = spawned(cmd, writer, gate, launch)
        gate.pass(pid, told || ->(_pid) {})
        pid
      end

      # Once spawned, the command's ends of the pipes are its own.
      def self.spawned(cmd, writer, gate, launch)
        spawn(cmd, writer, gate, launch)
      rescue StandardError
        gate.shut
        raise
      ensure
        [writer, gate.child_end].each(&:close)
      end

      def self.spawn(cmd, writer, gate, launch)
        Process.spawn(GitEnvironment::CLEAN.merge(launch.env), format(GATED, "#{launch.priority}#{cmd}"),
                      out: writer, err: writer, 9 => gate.child_end, pgroup: true, chdir: launch.chdir,
                      **launch.descriptors)
      end
      private_class_method :spawned, :spawn
    end
  end
end
