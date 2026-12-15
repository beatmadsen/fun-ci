# frozen_string_literal: true

module FunCi
  module Persistence
    # When the daily cleanup last ran, and how it went (architecture.md, State
    # and its lifetimes): one row, claimed in one statement, so of two
    # processes claiming the day at once only one cleans up. The migration
    # stamps the row with its own time, so the first cleanup comes a day later.
    class LeftoverSweeps
      DAY = 86_400

      TABLE = <<~SQL
        CREATE TABLE IF NOT EXISTS leftover_sweeps (
          id INTEGER PRIMARY KEY, claimed_at INTEGER, finished_at INTEGER, removed INTEGER, errors INTEGER, error TEXT
        )
      SQL

      SEED = "INSERT OR IGNORE INTO leftover_sweeps (id, claimed_at) VALUES (1, CAST(strftime('%s', 'now') AS INTEGER))"

      # A cleanup's bytes removed, its count of errors and the first one's line.
      Tally = Data.define(:removed, :errors, :error)

      # The last cleanup claimed: its tally is nil until it has finished.
      Last = Data.define(:claimed_at, :finished_at, :tally)

      def initialize(db)
        @db = db
      end

      def due?(now)
        claimed_at = @db.get_first_value("SELECT claimed_at FROM leftover_sweeps WHERE id = 1")
        !claimed_at.nil? && claimed_at + DAY <= now.to_i
      end

      # `now` when this process claimed the day; nil otherwise. A claim counts
      # from nothing removed, which tells a cleanup apart from the migration's stamp.
      def claim(now)
        @db.execute("UPDATE leftover_sweeps SET claimed_at = ?, finished_at = NULL, removed = 0, errors = 0, " \
                    "error = NULL WHERE id = 1 AND claimed_at + ? <= ?", [now.to_i, DAY, now.to_i])
        now if @db.changes == 1
      end

      def finish(tally, at:)
        @db.execute("UPDATE leftover_sweeps SET finished_at = ?, removed = ?, errors = ?, error = ? WHERE id = 1",
                    [at.to_i, tally.removed, tally.errors, tally.error])
      end

      # nil when no cleanup was ever claimed, the table included.
      def last
        return nil unless table?

        row = @db.execute("SELECT claimed_at, finished_at, removed, errors, error FROM leftover_sweeps " \
                          "WHERE id = 1 AND removed IS NOT NULL").first
        row && last_of(row)
      end

      private

      def table? = !@db.get_first_value("SELECT 1 FROM sqlite_master WHERE name = 'leftover_sweeps'").nil?

      def last_of(row)
        claimed_at, finished_at, removed, errors, error = row
        tally = finished_at && Tally.new(removed: removed, errors: errors, error: error)
        Last.new(claimed_at: Time.at(claimed_at), finished_at: finished_at && Time.at(finished_at), tally: tally)
      end
    end
  end
end
