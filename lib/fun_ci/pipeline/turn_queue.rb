# frozen_string_literal: true

require "fileutils"
require_relative "lock_file"

module FunCi
  module Pipeline
    # A slow suite's place among its branch's: where its run's commit arrived
    # (Persistence::Arrival), then its stage's id, so of two runs of one
    # commit the later is the newer.
    TurnTicket = Data.define(:place, :id) do
      def name = format("%<place>020d-%<id>020d.lock", place: place, id: id)
    end

    # The tickets of a branch's slow suites waiting or running, as files in
    # `dir`, each holding an flock on its own until its turn is over. A ticket
    # appears already held (locked under a name of its own, then renamed), so
    # one nobody holds was left by a suite that died, and goes.
    class TurnQueue
      # A ticket's name, and the name it is locked under before the rename.
      TICKET = /\A\d{20}-\d{20}\.lock(?:\.\d+\.new)?\z/
      # What a lock file of the queue's or its branch's turn guards besides
      # itself, for LockFile.remove_if_free to remove: nothing.
      NOTHING_GUARDED = -> {}

      # Blocks until the suite holding the ticket at each of `paths` is done.
      WAIT = ->(paths) { paths.each { |path| TurnQueue.wait_on(path) } }

      def self.wait_on(path)
        File.open(path) { |file| file.flock(File::LOCK_SH) }
      rescue Errno::ENOENT
        nil
      end

      # make_dir: makes the queue's folder.
      def initialize(dir, make_dir: FileUtils.method(:mkdir_p))
        @dir = dir
        @make_dir = make_dir
      end

      # Holds `ticket` in the queue until the block returns.
      def holding(ticket)
        path = File.join(@dir, ticket.name)
        file = enter(path)
        yield
      ensure
        FileUtils.rm_f(path) if file
        file&.close
      end

      # Removes the free tickets one by one, a staged one included, then the
      # folder, which goes only once nothing is in it: a suite enters its
      # ticket before it takes its branch's turn. Whether the folder is gone,
      # as one already gone is.
      def remove_if_free
        tickets.each { |path| remove_free_ticket(path) }
        Dir.rmdir(@dir)
        true
      rescue Errno::ENOENT
        true
      rescue Errno::ENOTEMPTY, Errno::EEXIST
        false
      end

      # The tickets held of suites newer than `ticket`'s, as a Set of paths.
      def newer_than(ticket)
        Dir.glob(File.join(@dir, "*.lock")).select { |path| live?(path) && File.basename(path) > ticket.name }.to_set
      end

      private

      # A remover may take the folder away between its making and the ticket's.
      def enter(path)
        LockFile::TRIES.times do
          file = ticket(path)
          return file if file
        end
        raise LockFile::Unsteady, "#{@dir} was removed under each of #{LockFile::TRIES} entries"
      end

      def ticket(path)
        @make_dir.call(@dir)
        staged = locked("#{path}.#{Process.pid}.new")
        File.rename(staged.path, path)
        staged
      rescue Errno::ENOENT
        staged&.close
        nil
      end

      def locked(path) = File.new(path, File::RDWR | File::CREAT, 0o644).tap { |file| file.flock(File::LOCK_EX) }

      # A ticket nobody holds was left by a suite that died, and goes. One
      # gone meanwhile reads as live: waiting on it ends at once.
      def live?(path) = !remove_free_ticket(path)

      def tickets = Dir.children(@dir).grep(TICKET).map { |name| File.join(@dir, name) }
      def remove_free_ticket(path) = LockFile.remove_if_free(path, &NOTHING_GUARDED)
    end
  end
end
