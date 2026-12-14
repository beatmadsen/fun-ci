# frozen_string_literal: true

require_relative "../pipeline/lock_file"
require_relative "../pipeline/slot"

module FunCi
  module Jobs
    # Each job's worktree and the lock beside it, under a project's
    # Worktrees#jobs_root: `<name>` and `<name>.lock`. Whoever holds
    # a job's lock runs it, so it runs once at a time, and a lock dies with
    # the process that held it.
    class Locks
      def initialize(root)
        @root = root
      end

      # The job's worktree, held through its lock as a Pipeline::Slot, or nil
      # while another process holds it. The taker stamps the lock, so its
      # last change says when the job last ran.
      def take(name)
        path = File.join(@root, name)
        lock = Pipeline::LockFile.take_if_free("#{path}.lock")
        lock && Pipeline::Slot.new(path, Pipeline::LockFile.stamped(lock), lock.path)
      end
    end
  end
end
