# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/pipeline/process_runner"
require_relative "../../support/process_deadline"
require_relative "../../support/lifeline"
require_relative "../../support/fifo"
require "shellwords"

# What a command leaves running when it ends within its budget
# (acceptance-tests.md, AT-14.8), with real processes: the rest of its process
# group ends with it, and a process that started a session of its own stays;
# and a leader that ended while such a process holds its output keeps its
# group's id until the overrun's kill.
# What ProcessRunner asks of the group, and its budget, are decided in
# test/unit/test_process_runner_ends.rb.
class TestProcessRunnerLeftovers < Minitest::Test
  include ProcessDeadline

  class Host
    include FunCi::Pipeline::ProcessRunner
  end

  # Leaves for a session of its own, holding the FIFO ARGV[0] for writing,
  # says so through ARGV[1], waits to be let go through ARGV[2], then writes
  # `alive` to the first and ends.
  SESSION = "Process.setsid; life = File.open(ARGV[0], 'w'); File.write(ARGV[1], ''); " \
            "File.read(ARGV[2]); life.puts(:alive)"

  # Leaves for a session of its own, keeping the output it inherited, writes
  # its pid to ARGV[0], says so through ARGV[1], and stays until killed.
  DAEMON = "Process.setsid; File.write(ARGV[0], Process.pid.to_s); File.write(ARGV[1], ''); sleep"

  def setup = @dir = Dir.mktmpdir
  def teardown = FileUtils.remove_entry(@dir)

  def test_should_end_a_background_child_left_in_the_group
    Lifeline.open(@dir) do |lifeline|
      finish("#{lifeline.hold}; sleep 300 >/dev/null 2>&1 &", 30)

      assert(within_deadline { lifeline.all_ended? })
    end
  end

  # Its parent is still in the group as the command ends, so the group's
  # kill could find it among what left the group, as an overrun's does.
  def test_should_leave_a_process_that_started_a_session_of_its_own
    life, ready, release = %w[life ready release].map { |name| fifo(name) }
    File.open(life, File::RDONLY | File::NONBLOCK) do |reader|
      finish("(ruby -e #{Shellwords.escape(SESSION)} #{life} #{ready} #{release} & wait) >/dev/null 2>&1 & " \
             "read _ < #{ready}", 30)
      within_deadline { File.write(release, "go") }

      assert_equal("alive\n", within_deadline { reader.read })
    end
  end

  # The leader exits once the daemon has left; the daemon holds the output,
  # and the budget runs out once the leader has closed the FIFO it holds,
  # as it exits. The leader's state is Z (ended, not yet reaped) as the
  # overrun is seen, or the test says nothing of an ended leader. Signal 0
  # to the group finds it gone (ESRCH) only once the leader is reaped; a
  # group of only zombies answers EPERM on macOS.
  def test_should_keep_an_ended_leader_s_group_id_until_the_overrun_s_kill
    pid_file = File.join(@dir, "daemon.pid")
    leader = fifo("leader")
    seen = []
    overrun(daemon_holding_the_output(pid_file, leader), leader, ->(pid) { seen << [state(pid), group_answer(pid)] })

    assert_equal [["Z", :held]], seen
  ensure
    Process.kill("KILL", Integer(File.read(pid_file))) if pid_file && File.exist?(pid_file)
  end

  private

  # The leader holds the FIFO `leader` open for writing; the daemon doesn't.
  def daemon_holding_the_output(pid_file, leader)
    ready = fifo("ready")
    "exec 3> #{leader}; ruby --disable-gems -e #{Shellwords.escape(DAEMON)} #{pid_file} #{ready} 3>&- & " \
      "read _ < #{ready}"
  end

  # The first letter of what ps says of the process's state: Z for a zombie.
  def state(pid) = `ps -o stat= -p #{pid}`.strip[0].to_s

  def group_answer(pid)
    Process.kill(0, -pid)
    :held
  rescue Errno::EPERM
    :held
  rescue Errno::ESRCH
    :free
  end

  def overrun(script, leader, before_kill)
    launch = FunCi::Pipeline::ProcessRunner::Launch.new(before_kill: before_kill, drain: 0)
    command = "sh -c #{Shellwords.escape(script)}"
    within_deadline { Host.new.run_process_with_timeout(command, 1, launch: launch, timer: out_once_closed(leader)) }
  end

  # A budget that runs out once whoever opened the FIFO for writing has closed it.
  def out_once_closed(fifo)
    lambda do |_reading, _budget|
      Fifo.read(fifo)
      false
    end
  end

  def fifo(name) = File.join(@dir, name).tap { |path| File.mkfifo(path) }

  def finish(script, budget)
    within_deadline { Host.new.run_process_with_timeout("sh -c #{Shellwords.escape(script)}", budget) }
  end
end
