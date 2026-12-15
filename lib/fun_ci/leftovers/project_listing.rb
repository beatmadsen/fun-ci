# frozen_string_literal: true

require_relative "size"
require_relative "wording"

module FunCi
  module Leftovers
    # The lines `fun-ci prune --dry-run` prints in a project (acceptance-tests.md,
    # AT-14.20): each of fun-ci's entries for it as its size and its place,
    # then the total.
    class ProjectListing
      NOTHING = "Nothing of fun-ci's to remove."

      # entries: the project's (ProjectEntries); size: how many bytes a path takes.
      def initialize(state_dir, entries, size: Size.method(:of))
        @wording = Wording.new(state_dir)
        @entries = entries
        @size = size
      end

      def lines
        sizes = @entries.own.to_h { |path| [path, @size.call(path)] }
        return [NOTHING] if sizes.empty?

        [*sizes.map { |path, bytes| "#{format("%4s", Size.words(bytes))}  #{@wording.place(path)}" },
         "Total: #{Size.words(sizes.values.sum)}"]
      end
    end
  end
end
