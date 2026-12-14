# frozen_string_literal: true

module FunCi
  module Leftovers
    # What the kinds of leftover look through: fun-ci's state folder, its
    # database (nil when there is none) and the time they judge disuse against.
    Machine = Data.define(:state_dir, :db, :now)
  end
end
