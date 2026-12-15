# frozen_string_literal: true

require_relative "../pipeline/process_runner"

module FunCi
  module Trunk
    # Waits for a fetch to end without reaping its shell, the leader of its
    # process group, so the group's id stays taken until Fetch#release reaps
    # it, which the run does only once its record of the group (fetch_pgid)
    # is cleared. Ruby can't learn how a process exited without reaping it,
    # so the shell says so on a pipe of its own: one line, its git's exit
    # code (Fetch#command), read until the deadline and never to the pipe's
    # end, which a process the shell left behind could hold open.
    class FetchEnding
      include Pipeline::ProcessRunner

      # What the fetch printed, git's exit code (nil when the shell said
      # none: it was killed, or the line is no number), and whether the
      # deadline passed first.
      Ended = Data.define(:output, :code, :over)

      # The exit code a status line says, or nil.
      def self.code(line) = line&.match?(/\A\d+\n?\z/) ? line.to_i : nil

      # launch: the fetch's ProcessRunner::Launch; timer: ProcessRunner::BUDGET's.
      def initialize(launch, timer)
        @launch = launch
        @timer = timer
      end

      # begun: a Fetch::Begun.
      def call(begun, deadline)
        pid = begun.started.leader.pid
        reading = Thread.new { read_until_closed(begun.started.reader, @launch.output) }
        saying = Thread.new { said(begun.status) }
        @timer.call(saying, deadline) ? ended(pid, reading, saying.value) : overran(pid, reading)
      ensure
        closing(begun)
      end

      private

      def closing(begun) = [begun.status, begun.started.reader].each { |io| ignoring_errors { io.close } }

      def said(status)
        status.gets
      rescue IOError
        # Closed as the deadline passed, with nothing said.
      end

      # The shell has said, so git has exited: its output ends with the shell,
      # or is cut at the drain, and what is left of the group with it.
      def ended(pid, reading, line)
        reading.join(@launch.drain)
        @launch.group_end.finished(pid)
        Ended.new(output: text(@launch.output), code: FetchEnding.code(line), over: false)
      end

      def overran(pid, reading)
        @launch.group_end.overran(pid)
        Ended.new(output: drained(reading, @launch), code: nil, over: true)
      end
    end
  end
end
