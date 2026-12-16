# frozen_string_literal: true

require_relative "../persistence/database"
require_relative "../persistence/pipeline_recorder"
require_relative "trigger_params"
require_relative "../setup/project_config"
require_relative "../trunk/first_fetch"
require_relative "../jobs/committed"
require_relative "../jobs/due_jobs"
require_relative "../jobs/job_fork"
require_relative "../leftovers/cleanup_wording"
require_relative "../leftovers/daily_start"

module FunCi
  module Pipeline
    class PipelineForker
      # A run started, what to say before the project's first fetch of its
      # trunk, if this is it, why the daily and weekly jobs didn't start, if
      # they didn't, and the warning of a daily cleanup that went wrong, when
      # this run is to start the next.
      Forked = Data.define(:notice, :jobs, :cleanup)

      class Forked
        def initialize(notice:, jobs: nil, cleanup: nil) = super
      end

      # Answers a Forked, or false in a project not set up for fun-ci. What the
      # run prints goes nowhere, so the notice is worked out here, before the
      # fork. The project's due jobs start beside the run, each in a process
      # of its own (design.md, Daily and weekly jobs), once the run has
      # started, and trouble starting them never stops it. jobs: what starts
      # them, given the commit (by its full SHA, as the run keeps it) and the
      # database's path.
      def self.fork_pipeline(commit_hash:, branch:, db_path:, jobs: method(:start_due_jobs))
        return false unless Setup::ProjectConfig.new(Dir.pwd).validate.empty?

        said = before_fork(db_path)
        commit = Commit.new(sha: Seams.full_sha(commit_hash) || commit_hash, branch: branch)
        Process.detach(fork { run_in_child(commit_hash: commit.sha, branch: branch, db_path: db_path) })
        Forked.new(**said, jobs: trouble { jobs.call(commit, db_path) })
      end

      # What went wrong starting the jobs, or nil.
      def self.trouble
        yield
        nil
      rescue StandardError => e
        "fun-ci: the daily and weekly jobs didn't start: #{e.message}"
      end

      # The first fetch's notice and the daily cleanup's warning. The
      # connection closes before the fork, which must not inherit it.
      def self.before_fork(db_path)
        db = Persistence::Database.connection(db_path)
        cleanup = Leftovers::CleanupWording.warning(Persistence::LeftoverSweeps.new(db), Time.now)
        { notice: Trunk::FirstFetch.notice(Dir.pwd, db), cleanup: cleanup }
      ensure
        db&.close
      end

      # Which jobs are due, and when each one's turn comes, is read before any
      # fork, which must not inherit the connection. fork: what starts each,
      # with the project's worktrees, whose repository is read once for both.
      # committed: what lists the jobs the commit holds.
      def self.start_due_jobs(commit, db_path, fork: Jobs::JobFork.new(project: Dir.pwd, db_path: db_path),
                              committed: Jobs::Committed.new(Dir.pwd))
        due_jobs(db_path, fork.checkout, committed.jobs(commit.sha)).each { |job, at| fork.start(job, commit, at: at) }
      end

      def self.due_jobs(db_path, checkout, jobs)
        db = Persistence::Database.connection(db_path)
        Jobs::DueJobs.new(checkout, db, jobs, now: Time.now).starts
      ensure
        db&.close
      end

      # Trigger requires this file, through TriggerCommand, so it is loaded
      # here, where it is used, rather than above. The run leads a session of
      # its own, so that ending the shell that committed doesn't end it. The
      # daily cleanup, when due, starts once the foreground stages are done
      # and the slot is free (acceptance-tests.md, AT-14.19).
      def self.run_in_child(commit_hash:, branch:, db_path:)
        Process.setsid
        require_relative "trigger"
        recorder = Persistence::DbRecorder.new(Persistence::Database.connection(db_path))
        trigger = trigger(commit_hash, branch, recorder)
        trigger.run
        trigger.close
        Leftovers::DailyStart.new(db_path).call
      end

      # The slow suite forks from here as it does in the foreground, so the
      # fast suite, whose verdict a push waits for, runs beside it.
      def self.trigger(commit_hash, branch, recorder)
        Trigger.new(project: Dir.pwd, commit: Commit.new(sha: commit_hash, branch: branch),
                    io: Io.new(stdout: File.open(File::NULL, "w")), seams: Seams.new(recorder: recorder))
      end
      private_class_method :trigger, :before_fork, :due_jobs, :trouble
    end
  end
end
