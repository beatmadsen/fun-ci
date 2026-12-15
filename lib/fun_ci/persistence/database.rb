# frozen_string_literal: true

require "sqlite3"
require_relative "schema"

module FunCi
  module Persistence
    # A connection to fun-ci's database, set up one process at a time, and
    # migrated to its tables (Schema).
    module Database
      # Opening and migrating hold an exclusive lock on a file beside the
      # database, so fun-ci processes starting at once set it up one at a time.
      # SQLite's busy timeout doesn't cover the switch to WAL, and a column can
      # appear between one process's check and its ALTER.
      def self.connection(db_path, open: SQLite3::Database.method(:new))
        with_setup_lock(db_path) { configure(open.call(db_path)) }
      end

      def self.migrate!(db)
        with_setup_lock(db.filename("main")) { Schema.apply(db) }
      end

      def self.with_setup_lock(db_path)
        File.open("#{db_path}.setup-lock", File::RDWR | File::CREAT, 0o644) do |lock|
          lock.flock(File::LOCK_EX)
          yield
        end
      end
      private_class_method :with_setup_lock

      def self.configure(db)
        db.busy_timeout = 5000
        db.execute("PRAGMA journal_mode=WAL")
        db.execute("PRAGMA foreign_keys=ON")
        db
      end
      private_class_method :configure
    end
  end
end
