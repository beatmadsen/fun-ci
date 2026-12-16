# frozen_string_literal: true

require_relative "sqlite_connection_guard"
require_relative "stray_stderr_guard"
require_relative "confinement_guard"
require_relative "spawn_guard"
require_relative "minitest_guards"
require_relative "process_leak_guard"
require_relative "self_signal_guard"
require_relative "wall_clock_guard"

# Installs every guard of a test run. Their order counts:
# - ProcessLeakGuard comes after ConfinementGuard, since it watches the temp
#   roots ConfinementGuard makes.
# - A guard that wraps a method another guard wrapped before it runs first:
#   SpawnGuard refuses a spawn in a fast test before ConfinementGuard's hooks
#   read a git command's directory, and SqliteConnectionGuard counts only a
#   connection ConfinementGuard let open.
# - ConfinementGuard's check after each test is prepended last, so it comes
#   after every other after_teardown and catches an escape made in any of them.
module GuardInstallation
  def self.install
    install_guards
    configure_minitest
  end

  def self.install_guards
    [ConfinementGuard, StrayStderrGuard, SqliteConnectionGuard, SpawnGuard, SelfSignalGuard, WallClockGuard,
     MinitestGuards].each(&:install)
    ProcessLeakGuard.install(ConfinementGuard.roots)
  end

  # Minitest shells out to `diff -u` to show long strings that differ, which the
  # spawn guard would turn into an error; plain Expected/Actual output instead.
  def self.configure_minitest
    Minitest::Assertions.diff = nil
    Minitest::Test.prepend(ConfinementGuard::CheckAfterTest)
  end
end
