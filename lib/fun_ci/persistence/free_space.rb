# frozen_string_literal: true

module FunCi
  module Persistence
    # How many of a database file's pages are free, which SQLite keeps in the
    # file until a VACUUM gives them back.
    FreeSpace = Data.define(:free, :total, :page_size)

    # Methods reopened rather than in Data.define's block, which mutineer
    # would attribute to the module.
    class FreeSpace
      def self.of(db)
        new(free: db.get_first_value("PRAGMA freelist_count"), total: db.get_first_value("PRAGMA page_count"),
            page_size: db.get_first_value("PRAGMA page_size"))
      end

      # Whether a quarter of the file or more is free.
      def worth_returning? = free * 4 >= total

      def bytes = free * page_size
    end
  end
end
