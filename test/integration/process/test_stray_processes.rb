# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/stray_processes"
require_relative "../../support/process_deadline"
require_relative "../../support/lifeline"
require_relative "../../support/fifo"
require_relative "../../support/forking_shell"

# What StrayProcesses stops is each found process's whole group, so that one
# listed before its group's leader, or whose leader names no directory, takes
# the rest of its group with it. Killing it alone let its shell carry on.
class TestStrayProcesses < Minitest::Test
  include ProcessDeadline

  # A group whose leader names no directory and whose member, a shell, names
  # `dir`; each waits for input only teardown ends, so only killing the group
  # ends the leader with a signal.
  MEMBER = %(sh -c "echo started; read _" "$NAMED"; read _)

  def setup
    @dir = Dir.mktmpdir("stray")
    reader, writer = IO.pipe
    @leader = leader(writer)
    writer.close
    within_deadline { reader.gets }
  end

  def teardown
    @hold.close
    FileUtils.rm_rf(@dir)
  end

  def test_should_kill_the_group_of_a_process_it_finds
    StrayProcesses.stop([@dir])

    assert_equal "KILL", Signal.signame(within_deadline { Process.wait2(@leader) }.last.termsig.to_i)
  end

  private

  def leader(out)
    input, @hold = IO.pipe
    Process.spawn({ "NAMED" => File.join(@dir, "member") }, "sh", "-c", MEMBER, in: input, out: out, err: File::NULL,
                                                                                pgroup: true).tap { input.close }
  end
end

# A process found by ps may die before its group is killed. On macOS a group
# left with only zombies refuses the signal (EPERM) instead of being gone
# (ESRCH), which aborted a run's sweep of a cancelled run's temp root.
class TestStrayProcessesGoneBeforeTheKill < Minitest::Test
  include ProcessDeadline

  def setup
    @pid = Process.spawn("true", pgroup: true)
    within_deadline { nil until zombie?(@pid) }
  end

  def teardown = Process.wait(@pid)

  def test_should_pass_over_a_group_whose_members_died_after_they_were_found
    assert_equal ["#{@pid} true"], StrayProcesses.kill_all({ @pid => [@pid, "true"] })
  end

  private

  def zombie?(pid) = `ps -o stat= -p #{pid}`.start_with?("Z")
end

# A group whose shell is forking as the KILL arrives keeps the child born in
# that fork (ForkingShell) unless it is killed again.
class TestStrayProcessesForkingGroup < Minitest::Test
  include ProcessDeadline

  def setup
    @dir = Dir.mktmpdir("stray")
    @lifeline = Lifeline.new(@dir)
    @shell = forking
  end

  def teardown
    @lifeline.close
    FileUtils.rm_rf(@dir)
  end

  def test_should_stop_every_member_of_a_group_whose_shell_is_forking
    StrayProcesses.stop([@dir])
    within_deadline { Process.wait(@shell) }

    assert(within_deadline { @lifeline.all_ended? })
  end

  private

  # A shell in a group of its own, named by its lifeline's path, once it forks.
  def forking
    Fifo.open(File.join(@dir, "forking")) do |forking|
      shell = Process.spawn("sh", "-c", "#{@lifeline.hold}; #{ForkingShell.bursts("echo > #{forking.path}")}",
                            pgroup: true, %i[out err] => File::NULL)
      within_deadline { forking.line }
      shell
    end
  end
end
