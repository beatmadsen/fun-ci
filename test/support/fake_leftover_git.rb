# frozen_string_literal: true

require "fileutils"

# Leftovers::Git without git: each repository's checkouts as a test gives
# them, and each worktree removal kept, its folder deleted as git deletes it.
class FakeLeftoverGit
  attr_reader :removals

  # checkouts: the paths of each repository's checkouts, by repository.
  def initialize(checkouts = {})
    @checkouts = checkouts
    @removals = []
  end

  def checkouts(repository) = @checkouts.fetch(repository, [])

  def remove_worktree(repository, path)
    @removals << [repository, path]
    FileUtils.rm_rf(path)
  end
end
