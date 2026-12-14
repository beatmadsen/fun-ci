# frozen_string_literal: true

require "fileutils"
require "tmpdir"
require_relative "fake_leftover_git"
require "fun_ci/leftovers/kinds/legacy_folders"
require "fun_ci/leftovers/machine"
require "fun_ci/pipeline/repository_record"
require "fun_ci/pipeline/worktrees"

# A repository traced from a project folder in a state folder of a test's
# own, and the entries of its `fun-ci/` folder, for the tests of
# Leftovers::Kinds::LegacyFolders.
module LegacyFoldersKit
  MACHINE_NOW = Time.new(2026, 12, 14, 12, 0, 0)

  def make_traced_repository
    @tmp = File.realpath(Dir.mktmpdir("legacy"))
    @repository = File.join(@tmp, "app", ".git").tap { |dir| FileUtils.mkdir_p(dir) }
    folder = File.join(state, "projects", FunCi::Pipeline::Worktrees.folder_name(@repository))
    FunCi::Pipeline::RepositoryRecord.write(folder, @repository)
  end

  def remove_traced_repository = FileUtils.rm_rf(@tmp)

  def state = File.join(@tmp, "state")
  def kind(git = FakeLeftoverGit.new) = FunCi::Leftovers::Kinds::LegacyFolders.new(machine, git: git)
  def machine = FunCi::Leftovers::Machine.new(state_dir: state, db: nil, now: MACHINE_NOW)

  def write(path)
    full = File.join(@repository, "fun-ci", path)
    FileUtils.mkdir_p(File.dirname(full))
    File.write(full, "")
    full
  end

  def remove_the_listed(git)
    kind = kind(git)
    kind.remove(kind.leftovers.first)
  end

  # A worktree of the repository kept elsewhere, and a link to it at the path.
  def linked_worktree(path)
    link = worktree(path)
    target = File.join(@tmp, File.basename(path))
    File.rename(link, target)
    File.symlink(target, link)
  end

  def worktree(path, repository: @repository)
    full = File.join(@repository, "fun-ci", path)
    FileUtils.mkdir_p(full)
    File.write(File.join(full, ".git"), "gitdir: #{repository}/worktrees/#{File.basename(path)}\n")
    full
  end
end
