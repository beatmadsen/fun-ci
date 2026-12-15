# frozen_string_literal: true

require "shellwords"
require_relative "../pipeline/process_runner"
require_relative "fetch_ending"
require_relative "resolver"

module FunCi
  module Trunk
    # How a fetch of the trunk went: nil error when it fetched.
    Fetched = Data.define(:error)

    # Fetches the trunk into a ref of fun-ci's own (architecture.md, Checking against the trunk,
    # Keeping the trunk fresh). An empty refmap keeps git from moving the
    # developer's remote-tracking ref too, and nothing may ask them anything:
    # ssh runs in batch mode unless they have an ssh command of their own.
    # Started in one thread, so its pid can be recorded, and finished in
    # another, killed with its process group at the deadline. Its shell, the
    # group's leader, is reaped only by #release (FetchEnding).
    class Fetch
      QUIET = { "GIT_TERMINAL_PROMPT" => "0", "SSH_ASKPASS_REQUIRE" => "never", "GCM_INTERACTIVE" => "never" }.freeze
      NO_PROMPT_SSH = 'if [ -z "$GIT_SSH_COMMAND" ] && ! git config --get core.sshCommand >/dev/null; then ' \
                      'export GIT_SSH_COMMAND="ssh -o BatchMode=yes -o ConnectTimeout=10"; fi; '
      OPTIONS = %w[--quiet --no-tags --no-write-fetch-head --no-recurse-submodules --no-auto-maintenance
                   --refmap=].freeze

      def self.ref_for(ref) = "refs/fun-ci/trunk/#{ref.remote}/#{ref.branch}"

      STOPPED = "git fetch was stopped before it finished"

      # A fetch begun: its command (ProcessRunner::Started), and the pipe its shell says git's exit code on.
      Begun = Data.define(:started, :status)

      # How a fetch went, from how it ended (FetchEnding::Ended).
      def self.fetched(ended, deadline)
        return Fetched.new(error: "no answer within #{deadline} s") if ended.over
        return Fetched.new(error: STOPPED) unless ended.code

        Fetched.new(error: ended.code.zero? ? nil : reason(ended.output))
      end

      # Why a fetch failed, from what git printed: its fatal line, else its first, else that it failed.
      def self.reason(output)
        lines = output.lines.map(&:strip).reject(&:empty?)
        (lines.find { |line| line.start_with?("fatal:") } || lines.first || "git fetch failed").to_s
      end

      # env: what the fetch finds in its environment besides fun-ci's own.
      def initialize(dir, env:)
        @launch = Pipeline::ProcessRunner::Launch.new(chdir: dir, env: QUIET.merge(env))
        @runner = Object.new.extend(Pipeline::ProcessRunner)
      end

      # Yields the fetch's pid before it runs; answers a Begun.
      def start(ref, &)
        status, said = IO.pipe
        Begun.new(started: @runner.start_process(Fetch.command(ref), @launch.with(said: said), &), status: status)
      rescue StandardError
        status&.close
        raise
      ensure
        said&.close
      end

      # Leaves the fetch's shell unreaped: call #release once nothing records its group.
      def finish(begun, deadline:, timer: Pipeline::ProcessRunner::BUDGET)
        Fetch.fetched(FetchEnding.new(@launch, timer).call(begun, deadline), deadline)
      end

      # Reaps the fetch's shell, freeing its pid and group id: once the fetch has ended.
      def release(begun) = begun.started.leader.reap

      # The shell command that fetches the ref and says git's exit code.
      def self.command(ref)
        refspec = "+refs/heads/#{ref.branch}:#{ref_for(ref)}"
        fetch = Shellwords.join(["git", "fetch", *OPTIONS, ref.remote, refspec])
        said = Pipeline::ProcessRunner::SAID
        "sh -c #{Shellwords.escape("#{NO_PROMPT_SSH}#{fetch} #{said}>&-; echo $? >&#{said}")}"
      end
    end
  end
end
