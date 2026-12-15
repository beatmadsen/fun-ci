# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../support/lifeline"
require "tmpdir"

# Closing a lifeline that is still held kills the holders' group, which may
# already be exiting under a kill of the code under test: macOS then refuses
# the signal with EPERM, or finds no process left, ESRCH. The test holds the
# lifeline itself, and the kill it injects answers as the kernel did. A holder
# in the test's own group (code that failed to give a process a group of its
# own) is refused, since killing that group would kill the test.
class TestLifeline < Minitest::Test
  def setup
    @dir = Dir.mktmpdir
  end

  def teardown
    FileUtils.remove_entry @dir
  end

  def test_should_close_when_the_holders_group_is_exiting
    assert_nil close_while_held(refusing_with(Errno::EPERM))
  end

  def test_should_close_when_the_holders_group_is_gone
    assert_nil close_while_held(refusing_with(Errno::ESRCH))
  end

  def test_should_refuse_to_kill_the_tests_own_group_when_a_holder_is_in_it
    assert_raises(Lifeline::SharedGroup) { close_while_held(never_called, group: Process.getpgrp) }
  end

  private

  def refusing_with(error) = ->(*) { raise error }

  def never_called = ->(*) { flunk "killed the test's own process group" }

  def close_while_held(kill, group: 4242)
    lifeline = Lifeline.new(@dir, kill: kill)
    File.write(File.join(@dir, "lifeline.group"), "#{group}\n")
    File.open(File.join(@dir, "lifeline"), "w") do |holder|
      holder.syswrite("held\n")
      lifeline.close
    end
  end
end
