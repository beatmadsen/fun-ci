# frozen_string_literal: true

require_relative "worktrees"
require_relative "../evidence/document"

module FunCi
  module Pipeline
    # A worktree a run can't have: git, or the disk, refused to make it or to
    # check the commit out in it (acceptance-tests.md, AT-1.19). Its message
    # is theirs.
    class NoSlot < StandardError
      # The stages a run starts in its slot.
      STAGES = %w[lint build].freeze

      # The block's value; what git or the disk refused it, raised as a NoSlot.
      def self.unless_refused
        yield
      rescue Worktrees::GitError, SystemCallError => e
        raise new(e.message)
      end

      # Fails the run as a failed lint or build does, recording both failed,
      # never run, with the reason as their evidence, then says why, even
      # where a stderr nobody reads any more refuses the line; the trigger's
      # exit code.
      def settle(recorder, stderr, sha)
        STAGES.each { |stage| unrun(recorder, stage) }
        recorder.foreground_done
        stderr.puts(line(sha))
        1
      rescue Errno::EPIPE
        1
      end

      # What the trigger says of it, in one line.
      def line(sha) = "fun-ci: #{sha[0, 7]} failed, as #{reason}"

      # Why the stages it was to run never ran.
      def reason = "its worktree couldn't be checked out: #{said}"

      private

      def unrun(recorder, stage)
        job_id = recorder.start_stage(stage)
        recorder.keep_evidence(job_id, Evidence::Document.unrun(reason))
        recorder.end_stage(job_id, "failed")
      end

      def said = message.lines.map(&:strip).reject(&:empty?).join(" ")
    end
  end
end
