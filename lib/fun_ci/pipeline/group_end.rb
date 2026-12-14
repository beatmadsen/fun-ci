# frozen_string_literal: true

require_relative "group_kill"
require_relative "process_tree"
require_relative "../evidence/process_table"

module FunCi
  module Pipeline
    # Ends what is left of a command's process group (GroupKill). After a
    # normal end, the rest of the group, but not what started a session of
    # its own, as a daemon meant to outlive the command does (AT-14.8): the
    # group's id is no other group's while any member lives. After an
    # overrun, the group and what it started that left it (ProcessTree),
    # found before the kill orphans them.
    class GroupEnd
      # kill: GroupKill's; table: what ps lists now, as Evidence::ProcessTable rows.
      def initialize(kill: GroupKill.method(:kill), table: Evidence::ProcessTable.method(:now))
        @kill = kill
        @table = table
      end

      def finished(pid) = @kill.call(pid, [])

      def overran(pid) = @kill.call(pid, ProcessTree.escaped([pid], @table.call))
    end
  end
end
