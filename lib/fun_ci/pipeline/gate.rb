# frozen_string_literal: true

require "io/nonblock"

module FunCi
  module Pipeline
    # A pipe a child process waits on until the caller opens it. Ruby makes
    # pipes non-blocking, and a child shares that setting with the parent, so
    # the child's end is made blocking: otherwise a child reading before the
    # caller has opened the gate fails instead of waiting.
    class Gate
      attr_reader :child_end

      def self.create
        child_end, opener = IO.pipe
        child_end.nonblock = false
        new(child_end, opener)
      end

      def initialize(child_end, opener)
        @child_end = child_end
        @opener = opener
      end

      # Lets the child through. A child that has gone already needs nothing.
      def open
        @opener.puts
      rescue Errno::EPIPE
        nil
      ensure
        @opener.close
      end

      # Tells the caller the child's pid (told), then lets the child through.
      # A caller that fails to take it turns the child away, and the child,
      # exiting 125 without running its command, is reaped: nothing recorded
      # its pid.
      def pass(pid, told)
        told.call(pid)
        open
      rescue StandardError
        shut
        Process.wait(pid)
        raise
      end

      # Closes the caller's end: a child waiting at the gate exits 125.
      def shut = @opener.close
    end
  end
end
