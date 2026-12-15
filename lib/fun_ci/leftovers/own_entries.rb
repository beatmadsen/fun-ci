# frozen_string_literal: true

require_relative "../jobs/folders"
require_relative "../pipeline/stage_dir_owner"
require_relative "../pipeline/turn_queue"
require_relative "local_disk"
require_relative "trace"

module FunCi
  module Leftovers
    # The entries of the state folder fun-ci made, known by their exact names
    # (architecture.md, State and its lifetimes); anything else in a project
    # folder is the project's, and stays.
    class OwnEntries
      # projects/<repository's name>-<12 hex of its git directory's digest>
      FOLDER = /\A.+-\h{12}\z/
      SLOT = /\Aslot-\d+\z/
      TURN = /\A\h{16}(?:\.lock)?\z/

      # disk: the filesystem's lstat, a port tests replace.
      def initialize(state_dir, disk: LocalDisk)
        @state_dir = state_dir
        @disk = disk
      end

      def project_folders
        root = File.join(@state_dir, "projects")
        children(root).grep(FOLDER).map { |name| File.join(root, name) }.select { |path| directory?(path) }
      end

      # The stems of a folder's turn files: each names a branch's lock
      # (<stem>.lock) and its queue folder (<stem>), either of which may be missing.
      def turns(slow_root)
        names = children(slow_root).grep(TURN).select { |name| turn_file?(File.join(slow_root, name)) }
        names.map { |name| File.join(slow_root, name.delete_suffix(".lock")) }.uniq
      end

      def tickets(queue) = children(queue).grep(Pipeline::TurnQueue::TICKET).map { |name| File.join(queue, name) }

      def stage_folders
        root = File.join(@state_dir, "stages")
        children(root).grep(Pipeline::StageDirOwner::NAME).map { |name| File.join(root, name) }
      end

      # The worktrees of the slots and the jobs in every project folder.
      def worktrees = project_folders.flat_map { |folder| slots(folder) + jobs(folder) }

      private

      def slots(folder) = within(File.join(folder, "worktrees"), SLOT).select { |path| ours?(path, folder) }
      def jobs(folder) = within(File.join(folder, "jobs"), Jobs::Folders::NAME).select { |path| ours?(path, folder) }

      def within(dir, name)
        children(dir).grep(name).map { |child| File.join(dir, child) }.select { |path| directory?(path) }
      end

      # A worktree whose .git names the repository the folder is named for;
      # any other is the project's (acceptance-tests.md, AT-14.12).
      def ours?(path, folder) = !Trace.worktree_repository(path, folder).nil?

      def turn_file?(path) = path.end_with?(".lock") ? file?(path) : directory?(path)
      def file?(path) = lstat(path)&.file?
      def directory?(path) = lstat(path)&.directory?

      def lstat(path)
        @disk.lstat(path)
      rescue Errno::ENOENT
        nil
      end

      def children(dir)
        Dir.children(dir).sort
      rescue Errno::ENOENT, Errno::ENOTDIR
        []
      end
    end
  end
end
