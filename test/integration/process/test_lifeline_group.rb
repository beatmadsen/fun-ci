# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/process_deadline"
require_relative "../../support/lifeline"
require_relative "../../support/fifo"
require_relative "../../support/forking_shell"
require "tmpdir"
require "shellwords"
require "io/nonblock"

# A holder need not lead its group, as a fetch's ssh does not: closing the
# lifeline still held kills the group the holder is in. The group's leader
# waits on a pipe the test holds, made blocking as Ruby's pipes are not, and
# not on the holder: a group's members are signalled one at a time, and under
# load a leader waiting on the holder saw it die and exited 0 before the KILL
# reached it.
class TestLifelineGroup < Minitest::Test
  include ProcessDeadline

  def setup
    @dir = Dir.mktmpdir
    @hold_in, @hold = IO.pipe
    @hold_in.nonblock = false
  end

  def teardown
    @hold.close
    FileUtils.remove_entry(@dir)
  end

  def test_should_kill_the_group_of_a_holder_that_leads_none_when_closed_while_held
    leader = Lifeline.open(@dir) { |lifeline| held_by_a_member(lifeline) }

    assert(within_deadline { Process.wait2(leader).last.signaled? })
  end

  private

  # The leader's pid, once the member it started holds the lifeline.
  def held_by_a_member(lifeline)
    Fifo.open(File.join(@dir, "ready")) do |ready|
      leader = leading_a_holder(lifeline, ready.path)
      within_deadline { ready.line }
      leader
    end
  end

  # The leader starts a member that holds the lifeline and says so in a line
  # on `ready`, and waits on the test's pipe; answers the leader's pid.
  def leading_a_holder(lifeline, ready)
    member = Shellwords.escape("#{lifeline.hold}; echo > #{ready}; exec sleep 300")
    Process.spawn("sh -c #{member} & read _ <&5", pgroup: true, 5 => @hold_in).tap { @hold_in.close }
  end
end

# A holder forking as the KILL arrives keeps the child born in that fork
# (ForkingShell) unless its group is killed again. A second lifeline, which
# the same shell holds, sees whether any member is left.
class TestLifelineForkingHolders < Minitest::Test
  include ProcessDeadline

  def setup
    @dir = Dir.mktmpdir
    @witness = Lifeline.new(folder("witness"))
    @lifeline = Lifeline.new(folder("closed"))
  end

  def teardown
    @witness.close
    FileUtils.remove_entry(@dir)
  end

  def test_should_stop_every_member_of_a_forking_holder_s_group_when_closed
    shell = forking
    @lifeline.close
    within_deadline { Process.wait(shell) }

    assert(within_deadline { @witness.all_ended? })
  end

  private

  def folder(name) = File.join(@dir, name).tap { |path| Dir.mkdir(path) }

  # A shell in a group of its own holding both lifelines, once it forks.
  def forking
    Fifo.open(File.join(@dir, "forking")) do |forking|
      shell = Process.spawn("sh", "-c", "#{@witness.hold(4)}; #{@lifeline.hold}; " \
                                        "#{ForkingShell.bursts("echo > #{forking.path}")}",
                            pgroup: true, %i[out err] => File::NULL)
      within_deadline { forking.line }
      shell
    end
  end
end
