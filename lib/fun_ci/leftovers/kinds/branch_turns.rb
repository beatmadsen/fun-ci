# frozen_string_literal: true

require_relative "../gone"
require_relative "../leftover"
require_relative "../own_entries"
require_relative "../size"
require_relative "../../pipeline/slot_lock"
require_relative "../../pipeline/slow_turns"

module FunCi
  module Leftovers
    module Kinds
      # A branch's turn files (Pipeline::SlowTurns): `slow/<16 hex>.lock` and
      # its queue folder, a leftover once nobody holds the lock or a ticket in
      # the queue, and neither has changed for a day (acceptance-tests.md,
      # AT-14.5). A slow suite entering or leaving the queue changes the folder.
      # The files are named for a digest of the branch, so the branch is named
      # when a run in the database names it.
      class BranchTurns
        def initialize(machine)
          @machine = machine
          @entries = OwnEntries.new(machine.state_dir)
        end

        def leftovers
          idle = last_changes.select { |stem, changed| changed < @machine.now - Gone::DAY && free?(stem) }
          names = branch_names
          idle.map { |stem, changed| leftover(stem, changed, names[File.basename(stem)]) }
        end

        # :removed, or :in_use while a slow suite holds the lock or a ticket.
        def remove(leftover)
          stem = leftover.path
          Pipeline::SlowTurns.new(File.dirname(stem)).remove_if_free(File.basename(stem))
        end

        private

        def last_changes
          stems = @entries.project_folders.flat_map { |folder| @entries.turns(File.join(folder, "slow")) }
          stems.to_h { |stem| [stem, last_change(stem)] }
        end

        def free?(stem) = ["#{stem}.lock", *@entries.tickets(stem)].none? { |path| Pipeline::SlotLock.held?(path) }

        # Both gone meanwhile reads as changed now: nothing left to list.
        def last_change(stem) = [stem, "#{stem}.lock"].filter_map { |path| mtime(path) }.max || @machine.now

        def mtime(path)
          File.lstat(path).mtime
        rescue Errno::ENOENT
          nil
        end

        # By the digest each branch's turn files are named for.
        def branch_names
          names = Hash.new("an unknown branch")
          return names if @machine.db.nil?

          branches = @machine.db.execute("SELECT DISTINCT branch FROM pipeline_runs WHERE branch IS NOT NULL").flatten
          names.merge!(branches.to_h { |branch| [digest(branch), "branch #{branch}"] })
        end

        def digest(branch) = File.basename(Pipeline::SlowTurns.new("").lock_path(branch), ".lock")

        def leftover(stem, changed, branch)
          reason = "turn files of #{branch}, no slow suite since #{changed.strftime("%Y-%m-%d")}"
          bytes = Size.of(stem) + Size.of("#{stem}.lock")
          Leftover.new(kind: self, path: stem, reason: reason, bytes: bytes)
        end
      end
    end
  end
end
