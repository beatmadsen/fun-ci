# frozen_string_literal: true

require "tmpdir"
require "fileutils"
require "fun_ci/persistence/database"

# A migrated SQLite database in a temp directory of its own, as @db.
module DatabaseTestSetup
  def setup_test_db
    @dir = Dir.mktmpdir
    db_path = File.join(@dir, "test.sqlite3")
    @db = FunCi::Persistence::Database.connection(db_path)
    FunCi::Persistence::Database.migrate!(@db)
  end

  def teardown_test_db
    @db.close
    FileUtils.remove_entry @dir
  end
end
