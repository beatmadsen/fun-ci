# frozen_string_literal: true

require_relative "../folder_leftover"
require_relative "../git"
require_relative "../leftover"
require_relative "../legacy_place"
require_relative "../own_entries"
require_relative "../size"
require_relative "../trace"
require_relative "../../jobs/folders"
require_relative "../../pipeline/lock_file"

module FunCi
  module Leftovers
    module Kinds
      # The folder fun-ci before 2.4 kept in a repository's git directory,
      # `<repository>/fun-ci/`, which nothing uses since (acceptance-tests.md,
      # AT-14.14). It held `worktrees/slot-<N>` and `jobs/<name>`, each beside
      # its lock. Only those entries go, and the folders once empty: anything
      # else in it stays, with the folders holding it.
      class LegacyFolders
        NAME = LegacyPlace::NAME
        # Each folder of fun-ci's in it, and the names it gave the entries there.
        ENTRIES = { "worktrees" => OwnEntries::SLOT, "jobs" => Jobs::Folders::NAME }.freeze
        REASON = "the folder of fun-ci before 2.4, which nothing uses"

        # git: Leftovers::Git, which removes worktrees with git's entries for them.
        def initialize(machine, git: Git.new(machine.state_dir))
          @entries = OwnEntries.new(machine.state_dir)
          @git = git
        end

        # Each traced repository's folder, at its absolute place, while
        # removing it would take something: an entry of fun-ci's, or a folder
        # of fun-ci's that is empty. Its size is that of fun-ci's entries.
        def leftovers
          repositories = @entries.project_folders.filter_map { |folder| Trace.repository(folder) }.uniq
          repositories.select { |repository| LegacyPlace.fun_ci_s?(repository) }.filter_map do |repository|
            leftover(repository, own_entries(repository))
          end
        end

        # :in_use when the place holds something else since the listing.
        def remove(leftover)
          repository = File.dirname(leftover.path)
          LegacyPlace.fun_ci_s?(repository) ? remove_own(repository) : :in_use
        end

        # Removes fun-ci's entries in the repository's folder, each under its
        # lock (made for one that has none), then its folders from the deepest
        # up; :in_use when a lock someone holds stays. A checkout or a link at
        # the folder's place is not fun-ci's, and nothing in it is touched.
        def remove_folder(repository) = LegacyPlace.fun_ci_s?(repository) ? remove_own(repository) : :removed

        private

        def remove_own(repository)
          root = File.join(repository, NAME)
          locks = ENTRIES.flat_map { |dir, name| guarded_locks(File.join(root, dir), name) }
          held = locks.reject { |lock| freed?(lock, repository) }
          [*ENTRIES.keys.map { |dir| File.join(root, dir) }, root].each { |dir| Dir.rmdir(dir) if emptied?(dir) }
          held.empty? ? :removed : :in_use
        end

        def leftover(repository, own)
          root = File.join(repository, NAME)
          return if own.empty? && folders(root).none? { |dir| emptied?(dir) }

          reason = "#{REASON}#{FolderLeftover.staying(foreign(root, own).size)}"
          Leftover.new(kind: self, path: root, reason: reason, bytes: own.sum { |path| Size.of(path) })
        end

        # The locks of fun-ci's names in its folders, and the worktrees of the
        # repository of those names, with a lock beside them or not.
        def own_entries(repository)
          ENTRIES.flat_map do |dir, name|
            path = File.join(repository, NAME, dir)
            locks(path, name) + named_folders(path, name).select { |entry| worktree_of?(entry, repository) }
          end
        end

        # Its folders, not links, the deepest first.
        def folders(root) = [*ENTRIES.keys.map { |dir| File.join(root, dir) }.select { |dir| directory?(dir) }, root]

        # The entries in its folders that are neither fun-ci's nor its folders.
        def foreign(root, own)
          folders = folders(root)
          folders.flat_map { |dir| Dir.children(dir).map { |name| File.join(dir, name) } } - own - folders
        end

        # An entry with no lock beside it gets one, which guards its removal
        # as any other's, as FolderRemoval does for a worktree.
        def guard_unlocked(dir, name)
          named_folders(dir, name).each { |folder| Pipeline::LockFile.take_if_free("#{folder}.lock")&.close }
        end

        # The folders, not links, in `dir` with fun-ci's names.
        def named_folders(dir, name)
          return [] unless directory?(dir)

          paths = Dir.children(dir).grep(name).map { |child| File.join(dir, child) }
          paths.select { |path| directory?(path) }
        end

        def guarded_locks(dir, name)
          guard_unlocked(dir, name)
          locks(dir, name)
        end

        def locks(dir, name)
          return [] unless directory?(dir)

          names = Dir.children(dir).select { |child| lock_of?(child, name) }
          names.map { |child| File.join(dir, child) }.select { |path| File.lstat(path).file? }
        end

        def lock_of?(child, name) = child.end_with?(".lock") && name.match?(child.delete_suffix(".lock"))

        # A worktree goes through git, and so does an entry git may still list
        # though its folder is gone; anything else at the path stays.
        def freed?(lock, repository)
          entry = lock.delete_suffix(".lock")
          Pipeline::LockFile.remove_if_free(lock) do
            @git.remove_worktree(repository, entry) if absent?(entry) || worktree_of?(entry, repository)
          end
        end

        def worktree_of?(entry, repository)
          return false unless directory?(entry)

          Trace.named_commons(File.join(entry, ".git")).include?(Git.real(repository))
        end

        # A folder, not a link, that holds nothing.
        def emptied?(dir) = directory?(dir) && Dir.empty?(dir)

        def directory?(path) = !absent?(path) && File.lstat(path).directory?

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
