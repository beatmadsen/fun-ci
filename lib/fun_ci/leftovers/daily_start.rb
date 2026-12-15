# frozen_string_literal: true

require "rbconfig"
require_relative "cleanup_process"
require_relative "../executable"
require_relative "../persistence/database"
require_relative "../persistence/leftover_sweeps"

module FunCi
  module Leftovers
    # Starts the daily cleanup from a background run, once its foreground
    # stages are done and its trigger has closed (architecture.md, State and
    # its lifetimes): `fun-ci prune --leftovers --daily`, in a process group
    # of its own. It runs at fun-ci's own priority, not the jobs': it holds
    # SQLite's write lock for each batch it deletes, which every other
    # connection waits on for at most 5 s. It waits for the cleanup, and kills its
    # group once it has run LIMIT seconds, so a git command stuck on a disk
    # that stopped answering leaves nothing behind. Nothing that goes wrong
    # here reaches the run.
    class DailyStart
      LIMIT = 300
      COMMAND = %w[prune --leftovers --daily].freeze

      # due: whether a cleanup is due, read from the database at db_path by
      # default; process: what spawns, waits for and kills it (CleanupProcess).
      def initialize(db_path, due: -> { DailyStart.due?(db_path) }, process: CleanupProcess.new)
        @due = due
        @process = process
      end

      # The connection closes before anything is spawned.
      def self.due?(db_path)
        db = Persistence::Database.connection(db_path)
        Persistence::LeftoverSweeps.new(db).due?(Time.now)
      ensure
        db&.close
      end

      def call
        return unless @due.call

        pid = @process.spawn(command)
        ended = @process.ended_within?(pid, LIMIT)
        @process.kill_group(pid) unless ended
      rescue StandardError
        nil
      end

      private

      def command = [RbConfig.ruby, EXE, *COMMAND]
    end
  end
end
