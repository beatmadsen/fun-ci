# frozen_string_literal: true

require_relative "../pipeline/git_environment"
require_relative "../pipeline/group_kill"
require_relative "command_reading"
require_relative "command_end"

module FunCi
  module Evidence
    # Runs a project's extractor command as stage scripts are run: in the
    # worktree, with the clean git environment, in a process group of its
    # own, killed with everything it started when `seconds` run out or when it
    # prints more than `limit` bytes; once it ends and its output has drained,
    # the rest of its group goes too (CommandEnd). Its stdin is a file in
    # `scratch`, and its stderr another. A process that leaves the group
    # (setsid) is left, so reading stops once the time and the drain are over.
    class CommandRunner
      Ran = Data.define(:stdout, :stderr, :exit_status, :killed)
      # bytes: the most of stdout kept; drain: seconds to read on after the command ends.
      Limits = Data.define(:bytes, :drain)
      LIMITS = Limits.new(bytes: 262_144, drain: 1)
      # Whether the command ended within `seconds`, given what waits for it (a Process.detach thread).
      BUDGET = ->(waiter, seconds) { waiter.join(seconds) }

      # timer: as BUDGET, which a test replaces to end the budget on a line its command writes.
      def initialize(dir:, scratch:, limits: LIMITS, timer: BUDGET)
        @dir = dir
        @scratch = scratch
        @limits = limits
        @timer = timer
      end

      # env: added to the command's environment for this run.
      def call(command, stdin:, seconds:, env: {})
        File.write(path("context.json"), stdin)
        reader, writer = IO.pipe
        pid = spawn(command, writer, env)
        writer.close
        ending = CommandEnd.new(Process.detach(pid), method(:kill))
        finish(ending, CommandReading.start(reader, @limits.bytes, ending.method(:stop)), seconds)
      end

      private

      def path(name) = File.join(@scratch, name)

      def spawn(command, writer, env)
        Process.spawn(Pipeline::GitEnvironment::CLEAN.merge(env), command,
                      in: path("context.json"), out: writer, err: path("stderr"), pgroup: true, chdir: @dir)
      end

      def finish(ending, reading, seconds)
        ended = ending.await(reading, ->(waiter) { @timer.call(waiter, seconds) }, @limits.drain)
        Ran.of(ended, File.binread(path("stderr")), @limits.bytes)
      end

      # Kills the command and all it started in its group, again while a
      # member lives: one KILL misses a child born in a fork it caught.
      def kill(pid) = Pipeline::GroupKill.kill(pid, [])
    end

    class CommandRunner
      class Ran
        # The run as kept, from how the command ended (a CommandEnd::Ended) and
        # its stderr: stdout cut to `limit` bytes, why it was killed, as UTF-8.
        def self.of(ended, stderr, limit)
          stdout = ended.stdout
          new(stdout: text(stdout.byteslice(0, limit)), stderr: text(stderr), exit_status: ended.status.exitstatus,
              killed: killed(ended.out_of_time, stdout.bytesize > limit))
        end

        def self.killed(out_of_time, overflowed)
          return :budget if out_of_time

          overflowed ? :overflow : nil
        end

        def self.text(bytes) = bytes.force_encoding(Encoding::UTF_8).scrub("?")
        private_class_method :killed, :text
      end
    end
  end
end
