# frozen_string_literal: true

require_relative "gone"
require_relative "own_entries"
require_relative "../jobs/folders"
require_relative "../pipeline/repository_record"
require_relative "../pipeline/waiting_slots"

module FunCi
  module Leftovers
    # One project folder's entries (architecture.md, State and its lifetimes):
    # fun-ci's, known by their names (OwnEntries), and the rest, which are the
    # project's. Each answer reads the folder as it is now.
    class FolderInventory
      SLOT_LOCK = /\A(slot-\d+)\.lock\z/
      JOB_LOCK = /\A(.+)\.lock\z/
      # The folders fun-ci makes in a project folder, the deepest first.
      SUBFOLDERS = %w[worktrees/waiting worktrees jobs slow].freeze

      attr_reader :folder

      def initialize(folder)
        @folder = folder
        @entries = OwnEntries.new(File.dirname(folder, 2))
      end

      # fun-ci's worktrees in this folder, slots' and jobs'.
      def worktrees = @entries.worktrees.select { |path| File.dirname(path, 2) == @folder }

      # The paths each guarded by the lock file beside it, `<path>.lock`:
      # fun-ci's worktrees, and the slots and jobs a lock or a waiting mark
      # names, whose worktree may be missing.
      def guarded = (worktrees + slot_locks + job_locks + marks.keys).uniq

      # The waiting marks, each by the path of its slot, whose lock guards it.
      def marks
        waiting = within("worktrees/#{Pipeline::WaitingSlots::DIR}")
        names_in(waiting, SLOT_LOCK).to_h { |name| [within("worktrees/#{name}"), File.join(waiting, "#{name}.lock")] }
      end

      # Each branch's turn files, by the path of its queue folder.
      def turns = @entries.turns(within("slow"))

      def record = within(Pipeline::RepositoryRecord::NAME)

      # fun-ci's entries here but the worktrees: those whose last change says
      # when the folder was last used.
      def stamps = [*locks, *turns, record].select { |path| File.exist?(path) }

      def own = worktrees + stamps

      # Every lock file of the folder's entries, whether or not it exists.
      def locks = (guarded + turns).map { |path| "#{path}.lock" } + marks.values

      # When fun-ci last used the folder: its stamps' newest change; for a
      # folder holding no entry at all, its own last change; otherwise nil.
      def last_use
        stamped = stamps.filter_map { |path| mtime(path) }.max
        stamped || (mtime(@folder) if foreign.empty?)
      end

      # Whether the folder has a stamp and none changed within the week before +now+.
      def unused_for_a_week?(now)
        last = last_use
        !last.nil? && last < now - Gone::WEEK
      end

      # The project's entries here, which stay.
      def foreign
        subfolders = SUBFOLDERS.map { |relative| within(relative) }
        [@folder, *subfolders].flat_map { |dir| children(dir) } - own - subfolders
      end

      def within(relative) = File.join(@folder, relative)

      private

      def slot_locks = names_in(within("worktrees"), SLOT_LOCK).map { |name| within("worktrees/#{name}") }
      def job_locks = names_in(within("jobs"), JOB_LOCK).grep(Jobs::Folders::NAME).map { |name| within("jobs/#{name}") }

      def mtime(path)
        File.lstat(path).mtime
      rescue Errno::ENOENT
        nil
      end

      def names_in(dir, pattern) = children(dir).filter_map { |path| File.basename(path)[pattern, 1] }

      def children(dir)
        Dir.children(dir).sort.map { |name| File.join(dir, name) }
      rescue Errno::ENOENT, Errno::ENOTDIR
        []
      end
    end
  end
end
