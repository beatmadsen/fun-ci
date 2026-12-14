# frozen_string_literal: true

require_relative "../git"
require_relative "../gone"
require_relative "../leftover"
require_relative "../own_entries"
require_relative "../size"
require_relative "../trace"
require_relative "../../pipeline/lock_file"
require_relative "../../pipeline/slot_lock"
require_relative "../../pipeline/waiting_slots"
require_relative "../../pipeline/worktree_pool"
require_relative "../../setup/project_config"

module FunCi
  module Leftovers
    module Kinds
      # A slot beyond its repository's pool: `worktrees/slot-<N>`, its lock and
      # its waiting mark, where N is at least the largest `worktree_slots` among
      # the repository's checkouts (2 where none sets it), a leftover once its
      # lock is free and nobody has taken the slot for a day
      # (acceptance-tests.md, AT-14.11). The pool stamps a slot's lock as it
      # takes it, and takes one beyond its size while a slow suite waits.
      class SlotsBeyondPool
        LOCK = /\Aslot-\d+\.lock\z/

        # git: Leftovers::Git, which lists the checkouts and removes worktrees.
        def initialize(machine, git: Git.new(machine.state_dir))
          @machine = machine
          @entries = OwnEntries.new(machine.state_dir)
          @git = git
        end

        # Each listed at its worktree, or at its lock where no worktree is left.
        def leftovers
          worktrees = @entries.worktrees
          @entries.project_folders.flat_map { |folder| beyond(folder, worktrees) }
        end

        # Under the slot's lock: the worktree, through git, then the waiting mark.
        def remove(leftover)
          slot = leftover.path.delete_suffix(".lock")
          return :in_use unless idle?(slot)

          removed = Pipeline::LockFile.remove_if_free("#{slot}.lock") { emptied(slot) }
          removed ? :removed : :in_use
        end

        private

        def beyond(folder, worktrees)
          slots = idle_slots(folder, worktrees)
          repository = Trace.repository(folder)
          return [] if slots.empty? || repository.nil? || !File.directory?(repository)

          pool = pool_size(repository)
          slots.select { |slot| number(slot) >= pool }.map { |slot| leftover(slot, pool) }
        end

        # A slot whose path is a worktree of fun-ci's, or nothing at all.
        def idle_slots(folder, worktrees)
          locks = Dir.glob(File.join(folder, "worktrees", "slot-*.lock")).select { |lock| lock?(lock) }
          slots = locks.map { |lock| lock.delete_suffix(".lock") }
          slots.select { |slot| (worktrees.include?(slot) || absent?(slot)) && idle?(slot) }
        end

        def pool_size(repository)
          sizes = @git.checkouts(repository).map { |checkout| Setup::ProjectConfig.new(checkout).worktree_slots }
          sizes.max || Pipeline::WorktreePool::DEFAULT_SIZE
        end

        def idle?(slot) = !Pipeline::SlotLock.held?("#{slot}.lock") && taken(slot) < @machine.now - Gone::DAY

        # When the slot was last taken; now for a lock gone meanwhile.
        def taken(slot)
          File.lstat("#{slot}.lock").mtime
        rescue Errno::ENOENT
          @machine.now
        end

        def emptied(slot)
          @git.remove_worktree(Trace.repository(File.dirname(slot, 2)), slot)
          Pipeline::LockFile.remove_if_free(Pipeline::WaitingSlots.mark_path(slot)) { slot }
        end

        def leftover(slot, pool)
          reason = "a slot beyond the pool of #{pool}, untaken since #{taken(slot).strftime("%Y-%m-%d")}"
          parts = [slot, "#{slot}.lock", Pipeline::WaitingSlots.mark_path(slot)]
          path = absent?(slot) ? "#{slot}.lock" : slot
          Leftover.new(kind: self, path: path, reason: reason, bytes: parts.sum { |part| Size.of(part) })
        end

        def lock?(path) = File.basename(path).match?(LOCK)
        def number(slot) = File.basename(slot)[/\d+\z/].to_i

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
