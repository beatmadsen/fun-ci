# frozen_string_literal: true

require "fun_ci/leftovers/kinds/dead_runs"
require "fun_ci/leftovers/machine"
require "fun_ci/persistence/database"
require "fun_ci/persistence/read_only_database"

# The kind of leftover that finds runs whose trigger died, over a test
# database: GONE's process is gone and LIVING's runs.
module DeadRunKit
  RUN = FunCi::Persistence::PipelineRun
  STAGE = FunCi::Persistence::StageJob
  CHECKOUT = "/work/shop"
  GONE = 4001
  LIVING = 4002
  ALIVE = ->(pid) { pid == LIVING }

  def setup = setup_test_db
  def teardown = teardown_test_db

  def run_of(trigger)
    run = RUN.create(@db, commit_hash: "abc1234", branch: "main", project_path: CHECKOUT)
    RUN.update_status(@db, run, "running")
    RUN.store_trigger_pid(@db, run, trigger)
    run
  end

  def kind(db: @db)
    machine = FunCi::Leftovers::Machine.new(state_dir: @dir, db: db, now: Time.now)
    FunCi::Leftovers::Kinds::DeadRuns.new(machine, alive: ALIVE, process_table: -> { [] })
  end

  def leftovers(db: @db) = kind(db: db).leftovers
end
