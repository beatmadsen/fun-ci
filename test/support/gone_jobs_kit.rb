# frozen_string_literal: true

require "fileutils"
require "time"
require "tmpdir"
require_relative "fake_leftover_git"
require "fun_ci/leftovers/kinds/gone_jobs"
require "fun_ci/leftovers/machine"
require "fun_ci/persistence/database"
require "fun_ci/persistence/raw_outputs"
require "fun_ci/pipeline/repository_record"
require "fun_ci/pipeline/worktrees"

# A repository whose checkout has the daily job `browser-checks`, its project
# folder and database in a state folder of a test's own, and the jobs' locks,
# worktrees and runs there, for the tests of Leftovers::Kinds::GoneJobs.
module GoneJobsKit
  NOW = Time.new(2026, 12, 14, 12, 0, 0)
  THREE_WEEKS_AGO = NOW - (21 * 86_400)

  def make_repository_s_folder
    @tmp = File.realpath(Dir.mktmpdir("jobs"))
    @repository = File.join(@tmp, "app", ".git").tap { |dir| FileUtils.mkdir_p(dir) }
    FileUtils.mkdir_p(File.join(checkout, ".fun-ci", "daily"))
    FileUtils.touch(File.join(checkout, ".fun-ci", "daily", "browser-checks.sh"))
    FunCi::Pipeline::RepositoryRecord.write(folder, @repository)
    @db = FunCi::Persistence::Database.connection(File.join(state, "db.sqlite3"))
    FunCi::Persistence::Database.migrate!(@db)
  end

  def remove_repository_s_folder
    @db.close
    FileUtils.rm_rf(@tmp)
  end

  def checkout = File.join(@tmp, "app")
  def state = File.join(@tmp, "state")
  def folder = File.join(state, "projects", FunCi::Pipeline::Worktrees.folder_name(@repository))

  # The repository's one checkout, and the jobs its branches' heads have.
  def git_with(branch_jobs: [])
    FakeLeftoverGit.new(checkouts: { @repository => [checkout] }, branch_jobs: { @repository => branch_jobs })
  end

  def job_lock(name, taken_at:)
    path = File.join(folder, "jobs", "#{name}.lock")
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, "4711")
    File.utime(taken_at, taken_at, path)
    path
  end

  def job_worktree(name)
    path = File.join(folder, "jobs", name)
    FileUtils.mkdir_p(path)
    File.write(File.join(path, ".git"), "gitdir: #{@repository}/worktrees/#{name}\n")
    path
  end

  # A run of the job in the checkout, with raw output; answers its id.
  def job_run(name, status: "completed")
    db.execute("INSERT INTO job_runs (project_path, job, cadence, status) VALUES (?, ?, 'daily', ?)",
               [checkout, name, status])
    db.last_insert_row_id.tap { |id| raw_outputs.write(id, "output of #{name}\n") }
  end

  # A finished run of the job that a checkout of a repository, this one
  # unless named, recorded at `at`, as runs name their repository.
  def repository_run(name, project:, at:, repository: @repository)
    stamp = at.utc.iso8601(3)
    db.execute("INSERT INTO job_runs (project_path, repository, job, cadence, status, started_at, completed_at) " \
               "VALUES (?, ?, ?, 'daily', 'completed', ?, ?)", [project, repository, name, stamp, stamp])
  end

  # A finished run of the job in the checkout, recorded at `at` as fun-ci
  # 2.5 recorded it, naming no repository.
  def checkout_run(name, at:)
    stamp = at.utc.iso8601(3)
    db.execute("INSERT INTO job_runs (project_path, job, cadence, status, started_at, completed_at) " \
               "VALUES (?, ?, 'daily', 'completed', ?, ?)", [checkout, name, stamp, stamp])
  end

  # A checkout of the repository that is gone.
  def gone_checkout = File.join(@tmp, "app-old")

  def remove_the_listed(git)
    kind = kind(git)
    kind.leftovers.each { |leftover| kind.remove(leftover) }
  end

  def raw_outputs = FunCi::Persistence::RawOutputs.for_jobs(File.join(state, "db.sqlite3"))

  def db = @db

  def kind(git, now: NOW, disk: FunCi::Leftovers::LocalDisk)
    FunCi::Leftovers::Kinds::GoneJobs.new(machine(now), git: git, disk: disk)
  end

  def leftovers(git, now: NOW, disk: FunCi::Leftovers::LocalDisk) = kind(git, now: now, disk: disk).leftovers
  def machine(now) = FunCi::Leftovers::Machine.new(state_dir: state, db: db, now: now)
end
