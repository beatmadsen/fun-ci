# frozen_string_literal: true

module FunCi
  # The gem's own `fun-ci`, which fun-ci starts again for a run or a cleanup
  # in a process of its own.
  EXE = File.expand_path("../../exe/fun-ci", __dir__)
end
