# frozen_string_literal: true

module FunCi
  module Leftovers
    # Something fun-ci left that nothing will use (architecture.md, State and
    # its lifetimes): the kind that found it and removes it, where it is, why
    # it is a leftover, and the bytes it takes on disk.
    Leftover = Data.define(:kind, :path, :reason, :bytes)
  end
end
