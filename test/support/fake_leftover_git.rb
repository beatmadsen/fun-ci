# frozen_string_literal: true

require "fileutils"

# Leftovers::Git without git: each repository's checkouts and its branches'
# jobs as a test gives them, and each worktree removal kept, its folder
# deleted as git deletes it.
class FakeLeftoverGit
  attr_reader :removals

  # checkouts: the paths of each repository's checkouts, by repository;
  # branch_jobs: the names of the jobs its branches' heads have, by repository.
  def initialize(checkouts: {}, branch_jobs: {})
    @checkouts = checkouts
    @branch_jobs = branch_jobs
    @removals = []
  end

  def checkouts(repository) = @checkouts.fetch(repository, [])
  def branch_jobs(repository) = @branch_jobs.fetch(repository, [])

  def remove_worktree(repository, path)
    @removals << [repository, path]
    FileUtils.rm_rf(path)
  end
end
