# frozen_string_literal: true

require_relative "../setup/project_config"
require_relative "worktree_pool"
require_relative "repository_record"
require_relative "in_place"

module FunCi
  module Pipeline
    # Where a pipeline for a commit runs: a slot from the project's worktree
    # pool, sized by .fun-ci/config, or, for a root commit's null SHA, which
    # no worktree can check out, the project directory itself.
    module Workspaces
      NULL_SHA = ("0" * 40).freeze

      # The pool's project folder names its repository before any slot is locked.
      def self.for(project, sha)
        return InPlace.new(project) if sha == NULL_SHA

        worktrees = Worktrees.new(project)
        RepositoryRecord.write(worktrees.folder, worktrees.repository)
        pool(worktrees, Setup::ProjectConfig.new(project))
      end

      def self.pool(worktrees, config)
        WorktreePool.new(worktrees, size: config.worktree_slots, clean: config.clean)
      end
    end
  end
end
