# frozen_string_literal: true

require_relative "../setup/project_config"
require_relative "../persistence/pipeline_recorder"
require_relative "trigger_params"
require_relative "trigger_command"
require_relative "slot_run"
require_relative "slow_turns"
require_relative "worktrees"
require_relative "no_slot"
require_relative "repository_record"
require_relative "stale_pipeline_canceller"
require_relative "workspaces"
require_relative "trunk_run"
require_relative "../trunk/checker"

module FunCi
  module Pipeline
    class Trigger
      NULL_SHA = Workspaces::NULL_SHA

      def self.run_from_args(args, io: Io.new, recorder: Persistence::NullRecorder.new, pipeline_forker: nil)
        TriggerCommand.new(io: io, recorder: recorder, pipeline_forker: pipeline_forker).run(args)
      end

      def initialize(project:, commit:, io: Io.new, seams: Seams.new)
        @project = project
        @commit = commit
        @io = io
        @seams = seams
      end

      def run
        config = Setup::ProjectConfig.new(@project)
        return handle_config_errors(config) if config.validate.any?

        full = full_sha
        return unknown_commit unless full

        @commit = @commit.with(sha: full)
        run_for(config)
      end

      # The background launcher swaps in a fresh recorder after forking, so
      # callers release the connection through the trigger, not their own copy.
      def close
        recorder.close
      end

      private

      def recorder = @seams.recorder
      # Runs are kept under the full SHA, whatever revision named the commit.
      def full_sha = @commit.sha == NULL_SHA ? NULL_SHA : @seams.commit_resolver.call(@commit.sha)

      # A run without a slot records its stages failed once the trunk check is
      # recorded, so its verdict is the last thing written of it.
      def run_for(config)
        start_run(config)
        checking_the_trunk { run_in(slot) }
      rescue NoSlot => e
        e.settle(recorder, @io.stderr, @commit.sha)
      end

      def slot = NoSlot.unless_refused { workspace.acquire(@commit.sha) }

      def workspace = @seams.workspace || Workspaces.for(@project, @commit.sha)
      def branch = Persistence::Branch.new(project: @project, name: @commit.branch)

      # The scripts come from the commit when it has them, so they match the
      # code they test; a project that keeps .fun-ci/ out of git uses its own.
      def config_for(slot)
        committed = Setup::ProjectConfig.new(slot.path)
        committed.folder_exists? ? committed : Setup::ProjectConfig.new(@project)
      end

      # The check is recorded by the recorder the run holds once its stages are
      # done, and before the run says its foreground is: until then, a reader
      # takes a check not yet recorded to be still going.
      def checking_the_trunk(&)
        trunk = TrunkRun.start(@seams.trunk || Trunk::Checker.for(@project), @commit.sha, recorder)
        @io.stdout.puts(trunk.notice) if trunk.notice
        finishing(trunk, &).tap { recorder.foreground_done }
      end

      # The check is recorded, and its fetch released, however the stages end.
      def finishing(trunk)
        yield
      ensure
        trunk.finish(recorder)
      end

      def handle_config_errors(config)
        config.validate.each { |e| @io.stdout.puts "fun-ci: #{e}" }
        unless config.folder_exists?
          @io.stdout.puts "Create .fun-ci/lint.sh, build.sh, fast.sh, and slow.sh to set up this project."
          @io.stdout.puts "Commit will proceed without CI."
        end
        0
      end

      def unknown_commit
        @io.stderr.puts "fun-ci: commit #{@commit.sha} not found in this repository."
        1
      end

      # A mistake in the config is named, and its defaults used.
      def start_run(config)
        config.settings_errors.each { |e| @io.stdout.puts "fun-ci: #{e}" }
        recorder.report_trouble_to(@io.stdout)
        cancel_stale_pipelines
        recorder.create_run(commit_hash: @commit.sha, branch: @commit.branch, project_path: @project)
      end

      # After forking the slow suite the run holds a recorder of its own.
      def run_in(slot)
        slot_run = SlotRun.new(commit: @commit, io: @io, seams: with_slow_turns, slot: slot)
        slot_run.run(config_for(slot)).tap { @seams = slot_run.seams }
      end

      # The folder the turns lock in names its repository first, as a root
      # commit's run takes no slot from the pool, which would have named it.
      def with_slow_turns
        return @seams if @seams.slow_turns

        worktrees = Worktrees.new(@project)
        RepositoryRecord.write(worktrees.folder, worktrees.repository)
        @seams.with(slow_turns: SlowTurns.new(worktrees.slow_turns_root))
      end

      def cancel_stale_pipelines
        return unless recorder.db

        recorder.tolerating do
          canceller = RunCanceller.new(process_table: @seams.process_table)
          StalePipelineCanceller.new(db: recorder.db, branch: branch, stdout: @io.stdout, run_canceller: canceller)
                                .cancel(new_commit_hash: @commit.sha)
        end
      end
    end
  end
end
