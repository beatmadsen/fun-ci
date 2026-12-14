# frozen_string_literal: true

require "sqlite3"

module FunCi
  module Persistence
    # The database opened to read, unmigrated and adding nothing beside it
    # (acceptance-tests.md, AT-14.4), unlike Database.connection, which takes
    # the setup lock and switches to WAL. A read-only connection still makes
    # the -wal and -shm files when they are missing, so a database nobody has
    # open is read as immutable instead; one that has them is open elsewhere,
    # and its write-ahead log holds rows not yet in the file.
    module ReadOnlyDatabase
      IMMUTABLE = SQLite3::Constants::Open::READONLY | SQLite3::Constants::Open::URI

      # nil where there is no database.
      def self.open(path)
        return nil unless File.file?(path)
        return SQLite3::Database.new(path, readonly: true) if File.exist?("#{path}-wal")

        SQLite3::Database.new("file:#{escaped(path)}?immutable=1", flags: IMMUTABLE)
      end

      # A URI's path keeps ?, # and % only escaped.
      def self.escaped(path) = path.gsub(/[?#%]/) { |char| format("%%%02X", char.ord) }
      private_class_method :escaped
    end
  end
end
