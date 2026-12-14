# frozen_string_literal: true

require "fileutils"

module FunCi
  module Pipeline
    # A lock file that a remover may take away while takers come and go
    # (architecture.md, the lock-file protocol). A taker locks the file, then
    # checks that its path still names the file it locked; a remover unlinks
    # the path only while it holds the lock. So two holders on two files of
    # one path can't happen.
    module LockFile
      # How many times a taker tries again after the path stopped naming the
      # file it opened. Removers only remove a file idle a day or more, so a
      # taker meets one removal at most; the bound stops a retry without end.
      TRIES = 10
      OPEN = ->(path) { File.new(path, File::RDWR | File::CREAT, 0o644) }
      EXISTING = ->(path) { File.new(path, File::RDONLY) }
      # A file the path no longer names, closed: the taker tries again.
      STALE = :stale
      WAIT = File::LOCK_EX
      NO_WAIT = File::LOCK_EX | File::LOCK_NB

      # Raised when the path stopped naming the opened file at every try.
      class Unsteady < StandardError; end

      # The open file holding the flock on the file `path` names, making its
      # folder and the file, once no other holder has it. `open` opens the
      # path for the taker.
      def self.take(path, open: OPEN) = taken(path, WAIT, open)

      # As take, but nil at once while another holds the lock.
      def self.take_if_free(path, open: OPEN) = taken(path, NO_WAIT, open)

      def self.taken(path, mode, open)
        TRIES.times do
          outcome = attempt(path, mode, open)
          return outcome unless outcome == STALE
        end
        raise Unsteady, "#{path} was removed or replaced under each of #{TRIES} takes"
      end

      # Writes the taker's pid into the lock it holds, so the file's last
      # change says when it was last taken.
      def self.stamped(file)
        file.truncate(0)
        file.write(Process.pid.to_s)
        file.flush
        file
      end

      # Removes the file at `path` once nobody holds it, holding its lock
      # while the block removes the thing it guards. False, removing nothing,
      # when the file is missing or held. The file goes whatever the block
      # answers, so a block that fails to remove the guarded thing raises,
      # which keeps the file. `open` opens the existing file for the remover.
      def self.remove_if_free(path, open: EXISTING)
        file = existing(path, open)
        return false unless file && locked_as_named?(path, file)

        yield
        File.unlink(path)
        true
      ensure
        file&.close
      end

      def self.attempt(path, mode, open)
        file = opened(path, open)
        return STALE unless file

        outcome = settled(path, file, mode)
        file.close unless outcome.equal?(file)
        outcome
      end

      def self.settled(path, file, mode)
        locked = file.flock(mode)
        return nil unless locked

        File.identical?(path, file) ? file : STALE
      end

      def self.opened(path, open)
        FileUtils.mkdir_p(File.dirname(path))
        open.call(path)
      rescue Errno::ENOENT
        nil
      end

      # Locks the file without waiting, and whether the path still names it.
      def self.locked_as_named?(path, file)
        locked = file.flock(NO_WAIT)
        locked && File.identical?(path, file)
      end

      def self.existing(path, open)
        open.call(path)
      rescue Errno::ENOENT
        nil
      end

      private_class_method :taken, :attempt, :settled, :opened, :locked_as_named?, :existing
    end
  end
end
