# frozen_string_literal: true

require_relative "../git"
require_relative "../gone"
require_relative "../job_rows"
require_relative "../leftover"
require_relative "../own_entries"
require_relative "../size"
require_relative "../trace"
require_relative "gone_checkouts"
require_relative "../../jobs/folders"
require_relative "../../pipeline/lock_file"
require_relative "../../pipeline/slot_lock"

module FunCi
  module Leftovers
    module Kinds
      # A daily or weekly job's worktree and lock, `jobs/<name>` and
      # `<name>.lock`, once no checkout of the repository and no local
      # branch's head has its script, its lock is free and nobody has taken
      # it for two weeks (acceptance-tests.md, AT-14.12); with it go its job
      # runs, their raw output and its hidden rows, but those of a checkout
      # GoneCheckouts takes, which go with that checkout's rows. The job
      # stamps its lock as it takes it.
      class GoneJobs
        UNTAKEN_FOR = 2 * Gone::WEEK

        # git: Leftovers::Git, which lists the checkouts and the branches' jobs, and removes worktrees;
        # disk: the filesystem Gone.path? reads.
        def initialize(machine, git: Git.new(machine.state_dir), disk: LocalDisk)
          @machine = machine
          @entries = OwnEntries.new(machine.state_dir)
          @git = git
          @gone = GoneCheckouts.new(machine, disk: disk)
        end

        # Each listed at its worktree, or at its lock where no worktree is left.
        def leftovers
          worktrees = @entries.worktrees
          @entries.project_folders.flat_map { |folder| gone(folder, worktrees) }
        end

        # Under the job's lock: the worktree, through git, then its rows.
        def remove(leftover)
          job = leftover.path.delete_suffix(".lock")
          rows = rows_of(job, Trace.repository(File.dirname(job, 2)))
          return :in_use unless free?(job) && old?(taken(job, rows))

          removed = Pipeline::LockFile.remove_if_free("#{job}.lock") { forgotten(job, rows) }
          removed ? :removed : :in_use
        end

        private

        def gone(folder, worktrees)
          jobs = idle_jobs(folder, worktrees)
          repository = Trace.repository(folder)
          return [] if jobs.empty? || repository.nil? || !File.directory?(repository)

          checkouts = @git.checkouts(repository)
          scripted_nowhere = unscripted(jobs, repository, checkouts)
          untaken(scripted_nowhere, repository, checkouts).map { |job, rows| leftover(job, rows) }
        end

        # Each job with its rows, of those the repository last ran two weeks ago or before.
        def untaken(jobs, repository, checkouts)
          rows = jobs.to_h { |job| [job, rows_of(job, repository, checkouts)] }
          rows.select { |job, of_job| old?(taken(job, of_job)) }
        end

        # The jobs whose scripts no checkout has, then no branch's head, which
        # git is asked for only while any is left.
        def unscripted(jobs, repository, checkouts)
          outside = without_scripts(jobs, checkouts.flat_map { |checkout| scripts(checkout) })
          outside.empty? ? outside : without_scripts(outside, @git.branch_jobs(repository))
        end

        # A job whose path is a worktree of fun-ci's, or nothing at all, and
        # whose lock is free and was last taken two weeks ago.
        def idle_jobs(folder, worktrees)
          locks = Dir.glob(File.join(folder, "jobs", "*.lock")).select { |lock| job_lock?(lock) }
          jobs = locks.map { |lock| lock.delete_suffix(".lock") }
          jobs.select { |job| (worktrees.include?(job) || absent?(job)) && free?(job) && old?(stamp(job)) }
        end

        def without_scripts(jobs, names) = jobs.reject { |job| names.include?(File.basename(job)) }

        def scripts(checkout)
          folders = Jobs::Folders::CADENCES.map { |cadence| File.join(checkout, ".fun-ci", cadence) }
          folders.flat_map { |dir| Dir.glob("*.sh", base: dir) }.map { |file| File.basename(file, ".sh") }
        end

        def free?(job) = !Pipeline::SlotLock.held?("#{job}.lock")
        def old?(time) = time < @machine.now - UNTAKEN_FOR

        # When the job was last taken: its lock's stamp, or the repository's
        # latest run of it where that is later (fun-ci 2.5 never stamped a job's lock).
        def taken(job, rows) = [stamp(job), rows.latest].compact.max

        # When the lock was last stamped; now for a lock gone meanwhile.
        def stamp(job)
          File.lstat("#{job}.lock").mtime
        rescue Errno::ENOENT
          @machine.now
        end

        def rows_of(job, repository, checkouts = @git.checkouts(repository))
          place = JobRows::Place.new(repository: repository, checkouts: checkouts, gone: gone_checkouts)
          JobRows.new(@machine.db, File.basename(job), place)
        end

        # The checkouts whose rows Kinds::GoneCheckouts takes, job runs and all.
        def gone_checkouts
          return [] if @machine.db.nil?

          Persistence::CheckoutRows.paths(@machine.db).select { |path| @gone.takes?(path) }
        end

        def forgotten(job, rows)
          @git.remove_worktree(rows.repository, job)
          rows.delete
        end

        def leftover(job, rows)
          runs = rows.runs
          reason = "a job no checkout or branch has, untaken since #{taken(job, rows).strftime("%Y-%m-%d")}, " \
                   "#{runs} job run#{"s" unless runs == 1}"
          path = absent?(job) ? "#{job}.lock" : job
          Leftover.new(kind: self, path: path, reason: reason, bytes: bytes(job, rows))
        end

        # Its worktree and lock, and its runs' raw output, which go with it.
        def bytes(job, rows) = [job, "#{job}.lock", *rows.raw_paths].sum { |path| Size.of(path) }

        def job_lock?(path) = Jobs::Folders::NAME.match?(File.basename(path, ".lock"))

        def absent?(path)
          File.lstat(path)
          false
        rescue Errno::ENOENT
          true
        end
      end
    end
  end
end
