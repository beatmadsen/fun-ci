# frozen_string_literal: true

require "fileutils"
require "fun_ci/pipeline/worktrees"

# A project folder under a test's state folder, named for a repository as
# fun-ci names it, with entries each last changed at a time the test gives.
class ProjectFolderFixture
  attr_reader :path, :repository

  # repository: the git common directory the folder is for; it need not exist.
  def initialize(state_dir, repository)
    @repository = repository
    @path = File.join(state_dir, "projects", FunCi::Pipeline::Worktrees.folder_name(repository))
  end

  # A worktree whose .git file names the folder's repository, as git writes it.
  def worktree(relative)
    folder = within(relative)
    FileUtils.mkdir_p(folder)
    File.write(File.join(folder, ".git"), "gitdir: #{@repository}/worktrees/#{File.basename(folder)}\n")
    folder
  end

  def file(relative, changed:, content: "")
    file = within(relative)
    FileUtils.mkdir_p(File.dirname(file))
    File.write(file, content)
    File.utime(changed, changed, file)
    file
  end

  def folder(relative, changed:)
    folder = within(relative)
    FileUtils.mkdir_p(folder)
    File.utime(changed, changed, folder)
    folder
  end

  def link(relative, target)
    link = within(relative)
    FileUtils.mkdir_p(File.dirname(link))
    File.symlink(target, link)
    link
  end

  def record(changed:) = file("repository", changed: changed, content: "#{@repository}\n")

  def within(relative) = File.join(@path, relative)
end
