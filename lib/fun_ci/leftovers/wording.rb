# frozen_string_literal: true

require_relative "size"

module FunCi
  module Leftovers
    # How `fun-ci prune --leftovers` names a leftover (acceptance-tests.md,
    # AT-14.4): its place under the state folder when it is there, and its line
    # as its size, its place and its reason.
    class Wording
      def initialize(state_dir)
        @state_dir = state_dir
      end

      def leftover(leftover) = "#{size(leftover.bytes)}  #{place(leftover.path)}  #{leftover.reason}"
      def place(path) = path.delete_prefix("#{@state_dir}/")

      private

      def size(bytes) = format("%4s", Size.words(bytes))
    end
  end
end
