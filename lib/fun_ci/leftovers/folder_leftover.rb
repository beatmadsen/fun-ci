# frozen_string_literal: true

require_relative "leftover"
require_relative "size"

module FunCi
  module Leftovers
    # A whole project folder as a leftover (acceptance-tests.md, AT-14.4): its
    # bytes are those of fun-ci's entries in it, and its reason says when it
    # was last used and how many of the project's entries stay.
    module FolderLeftover
      # inventory: the folder's FolderInventory, read once it qualifies;
      # cause: the reason's opening words, saying why it qualifies.
      def self.of(kind, inventory, cause)
        bytes = inventory.own.sum { |path| Size.of(path) }
        reason = "#{cause}, unused since #{inventory.last_use.strftime("%Y-%m-%d")}#{staying(inventory.foreign.size)}"
        Leftover.new(kind: kind, path: inventory.folder, reason: reason, bytes: bytes)
      end

      # The reason's ending that says how many of the project's entries stay.
      def self.staying(count)
        return "" if count.zero?

        count == 1 ? "; 1 entry of the project's stays" : "; #{count} entries of the project's stay"
      end
    end
  end
end
