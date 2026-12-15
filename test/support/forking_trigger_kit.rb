# frozen_string_literal: true

require_relative "trigger_test_kit"
require "fun_ci/persistence/database"
require "fun_ci/persistence/pipeline_recorder"
require "fun_ci/persistence/pipeline_run"

# A trigger that forks its slow suite as production does, over a database
# in a folder of the test's own; the test waits for the child with its
# Process::Waiter, so nothing polls or sleeps.
module ForkingTriggerKit
  # A slot held through a real flock, as WorktreePool hands them out.
  LockedWorkspace = Struct.new(:path, :lock_path) do
    def acquire(_sha)
      lock = File.new(lock_path, File::RDWR | File::CREAT)
      lock.flock(File::LOCK_EX)
      FunCi::Pipeline::Slot.new(path, lock)
    end
  end

  include FunCiTestProject
  include TriggerTestKit

  def setup
    @dir = Dir.mktmpdir("fun-ci-fork-test")
    @db_path = File.join(@dir, "test.sqlite3")
    FunCi::Persistence::Database.connection(@db_path).tap { |db| FunCi::Persistence::Database.migrate!(db) }.close
  end

  def teardown
    @children&.each(&:join)
    FileUtils.rm_rf(@dir)
  end

  private

  def run_pipeline(runner: scripted_runner, lock: nil, trunk: FakeTrunk::NONE)
    recorder = FunCi::Persistence::DbRecorder.new(FunCi::Persistence::Database.connection(@db_path))
    exit_code = in_project { |dir| run_and_close(forking_trigger(dir, recorder, runner, { lock: lock, trunk: trunk })) }
    @children = Thread.list.grep(Process::Waiter)
    exit_code
  end

  # A pipeline whose slow suite runs until the answered pipe end is closed.
  def run_pipeline_held
    gate, release = IO.pipe
    run_pipeline(runner: ->(cmd) { cmd.include?("slow.sh") ? wait_for(gate, release) : PASS })
    release
  end

  # Runs in the forked child, which holds its own copy of the write end and
  # has to close it before reading can end.
  def wait_for(gate, release)
    release.close
    [gate.read, FakeStatus.new(true, 0)]
  end

  # Seams left to their defaults fork the slow suite for real.
  # given: the slot's lock file (nil for none) and the trunk to check against.
  def forking_trigger(dir, recorder, runner, given)
    lock, trunk = given.values_at(:lock, :trunk)
    workspace = lock ? LockedWorkspace.new(dir, lock) : FunCi::Pipeline::InPlace.new(dir)
    seams = FunCi::Pipeline::Seams.new(command_runner: runner, recorder: recorder, commit_resolver: ->(sha) { sha },
                                       workspace: workspace, trunk: trunk, slow_turns: FakeSlowTurns.new)
    FunCi::Pipeline::Trigger.new(project: dir, commit: FunCi::Pipeline::Commit.new(sha: "abc1234", branch: "main"),
                                 io: quiet_io, seams: seams)
  end

  def run_and_close(trigger)
    trigger.run
  ensure
    trigger.close
  end

  def with_db
    db = FunCi::Persistence::Database.connection(@db_path)
    yield db
  ensure
    db&.close
  end
end
