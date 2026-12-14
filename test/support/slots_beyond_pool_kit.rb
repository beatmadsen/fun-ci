# frozen_string_literal: true

require "fileutils"
require "tmpdir"
require_relative "fake_leftover_git"
require "fun_ci/leftovers/kinds/slots_beyond_pool"
require "fun_ci/leftovers/machine"
require "fun_ci/pipeline/repository_record"
require "fun_ci/pipeline/waiting_slots"
require "fun_ci/pipeline/worktrees"

# A repository's project folder in a state folder of a test's own, its slots,
# and the repository's checkouts as FakeLeftoverGit gives them, for the tests
# of Leftovers::Kinds::SlotsBeyondPool.
module SlotsBeyondPoolKit
  NOW = Time.new(2026, 12, 14, 12, 0, 0)
  TWO_DAYS_AGO = NOW - (2 * 86_400)

  def make_repository_s_folder
    @tmp = File.realpath(Dir.mktmpdir("slots"))
    @repository = File.join(@tmp, "app", ".git").tap { |dir| FileUtils.mkdir_p(dir) }
    @state = File.join(@tmp, "state")
    @folder = File.join(@state, "projects", FunCi::Pipeline::Worktrees.folder_name(@repository))
    FunCi::Pipeline::RepositoryRecord.write(@folder, @repository)
  end

  def remove_repository_s_folder = FileUtils.rm_rf(@tmp)

  # A checkout of the repository for each size given, its config setting
  # worktree_slots to it (nil: no config).
  def checkouts_with(*sizes)
    checkouts = sizes.each_with_index.map { |size, index| checkout("checkout-#{index}", size) }
    FakeLeftoverGit.new(checkouts: { @repository => checkouts })
  end

  def checkout(name, size)
    path = File.join(@tmp, name)
    FileUtils.mkdir_p(File.join(path, ".fun-ci"))
    File.write(File.join(path, ".fun-ci", "config"), "worktree_slots: #{size}\n") if size
    path
  end

  def slot(number, taken_at:)
    path = File.join(@folder, "worktrees", "slot-#{number}")
    FileUtils.mkdir_p(path)
    File.write(File.join(path, ".git"), "gitdir: #{@repository}/worktrees/slot-#{number}\n")
    File.write("#{path}.lock", "4711")
    File.utime(taken_at, taken_at, "#{path}.lock")
    path
  end

  def mark(slot) = FunCi::Pipeline::WaitingSlots.mark_path(slot)
  def kind(git, now: NOW) = FunCi::Leftovers::Kinds::SlotsBeyondPool.new(machine(now), git: git)
  def leftovers(git, now: NOW) = kind(git, now: now).leftovers
  def machine(now) = FunCi::Leftovers::Machine.new(state_dir: @state, db: nil, now: now)
end
