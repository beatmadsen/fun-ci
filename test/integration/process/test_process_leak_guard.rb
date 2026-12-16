# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/probe_suite"
require_relative "../../support/process_deadline"
require "securerandom"

# Nothing a test run starts outlives it. A stage or job script a failed test
# left blocked ran on for hours, holding its job's lock, after its temp root
# was gone; at the end of a run, any process that names the run's temp root
# is killed, and the run fails, naming it.
class TestProcessLeakGuard < Minitest::Test
  include ProcessDeadline

  def setup = @marker = "leak-#{SecureRandom.hex(6)}"

  # Ends what `started` or a probe's leak started, if nothing killed it.
  def teardown
    @hold&.close
    @leak_end&.puts
    @leak_end&.close
  end

  def test_a_run_that_leaves_a_process_running_fails
    refute_predicate leaking_run.last, :success?
  end

  def test_a_run_that_leaves_a_process_running_names_it
    assert_match(/#{@marker}/, leaking_run.first)
  end

  def test_a_run_that_leaves_a_process_running_kills_it
    leaking_run

    assert_empty `ps -A -o command=`.lines.grep(/#{@marker}/)
  end

  # As a test's shell left with a file of the run's open, here its stdout,
  # held the output of a pipeline's stage open until its budget ran out.
  def test_a_run_that_leaves_a_process_holding_a_file_in_its_temp_root_fails
    refute_predicate holding_run.last, :success?
  end

  def test_a_run_that_leaves_a_process_holding_a_file_in_its_temp_root_names_it
    assert_match(/#{@marker}/, holding_run.first)
  end

  def test_a_run_that_leaves_a_process_holding_a_file_in_its_temp_root_kills_it
    holding_run

    assert_empty `ps -A -o command=`.lines.grep(/#{@marker}/)
  end

  def test_a_run_that_waits_for_its_processes_passes
    assert_predicate ProbeSuite.capture("Process.wait(#{spawn_naming_the_root})").last, :success?
  end

  # The mutation lane, and a run cut short, never reach the end of a run; the
  # next run stops what is left in the temp root of one that has finished. The
  # probe is a run outside the mutation lane, even when this test is in it.
  # The roots are in a directory of this test's own: the probes of tests in
  # other workers clear finished roots in the run's temp root, and one that
  # cleared this one before its process started would leave nothing to find.
  # Its name is short, since the probe's own root goes in it, and the parallel
  # executor's socket in that, whose path is capped at 104 bytes.
  def test_a_run_stops_what_is_left_running_from_a_finished_run
    parent = short_dir
    left = started(File.join(finished_root(parent), @marker))
    ProbeSuite.capture("nil", env: { "TMPDIR" => parent, "MUTATION_TESTING" => nil })

    assert_equal "KILL", Signal.signame(within_deadline { Process.wait2(left) }.last.termsig.to_i)
  end

  # Every test file and mutant of the mutation lane is a process of its own,
  # and a sweep from each, a ps forked from a large process, doubled the
  # lane's time; its boot sweeps once instead (the next test).
  def test_a_mutation_lane_test_process_leaves_finished_runs_alone
    parent = short_dir
    root = finished_root(parent)
    ProbeSuite.capture("nil", env: { "TMPDIR" => parent, "MUTATION_TESTING" => "1" })

    assert_path_exists root
  end

  def test_the_mutation_lane_s_boot_stops_what_a_finished_run_left
    parent = short_dir
    left = started(File.join(finished_root(parent), @marker))
    Open3.capture2e({ "TMPDIR" => parent, "MUTATION_TESTING" => "1" }, "ruby", "-I#{ProbeSuite::ROOT}/test",
                    "-I#{ProbeSuite::ROOT}/lib", "-e", 'require "mutation_boot"')

    assert_equal "KILL", Signal.signame(within_deadline { Process.wait2(left) }.last.termsig.to_i)
  end

  private

  # Short, for the socket path a probe's root holds.
  def short_dir = File.join(Dir.tmpdir, "r#{SecureRandom.hex(3)}").tap { |dir| Dir.mkdir(dir) }

  # A temp root named for a process that is not running, as a finished run's
  # is. No pid is that high on Linux or macOS, so none can reuse it, as one
  # that had exited could while the test ran.
  def finished_root(parent) = File.join(parent, "fci-99999999").tap { |root| Dir.mkdir(root) }

  # A shell named `name` that waits, forking nothing, for input only teardown
  # ends. It says it started once it runs: until it has exec'd, ps shows it by
  # this process's command line, which names no root. One that slept in a
  # child instead had that child killed alone, now and then, on a busy machine.
  def started(name)
    reader, writer = IO.pipe
    input, @hold = IO.pipe
    pid = Process.spawn("sh", "-c", "echo started; read _", name, in: input, out: writer, err: File::NULL, pgroup: true)
    [writer, input].each(&:close)
    within_deadline { reader.gets }
    pid
  end

  # A shell named by a path in the run's temp root, which waits on alone.
  def leaking_run = ProbeSuite.capture("Process.detach(#{spawn_naming_the_root(waiting: until_teardown)})")

  # A shell named by no path, which waits on alone with its stdout a file in the run's temp root.
  def holding_run
    ProbeSuite.capture("Process.detach(#{spawn_holding_a_file})")
  end

  def spawn_holding_a_file
    "IO.pipe.then { |r, w| Process.spawn('sh', '-c', 'echo started >&2; #{until_teardown}', '#{@marker}', " \
      "out: File.join(Dir.tmpdir, 'held'), err: w, pgroup: true).tap { w.close; r.gets } }"
  end

  # The probe's code for such a shell, answering its pid once it has said it started.
  def spawn_naming_the_root(waiting: ":")
    "IO.pipe.then { |r, w| Process.spawn('sh', '-c', 'echo started; #{waiting}', " \
      "File.join(Dir.tmpdir, '#{@marker}'), out: w, err: File::NULL, pgroup: true)" \
      ".tap { w.close; r.gets } }"
  end

  # A leaked shell's wait: for a line on a FIFO this test holds open, which
  # teardown writes, if the guard has not killed the shell. A leak that slept
  # 20 s ended on its own whenever its probe took longer than that from
  # spawning it to its run's end, as it did on a loaded machine, and the run
  # passed with nothing left to find.
  def until_teardown
    path = File.join(Dir.mktmpdir, "leak-end")
    File.mkfifo(path)
    @leak_end = File.open(path, File::RDWR)
    "read _ < #{path}"
  end
end
