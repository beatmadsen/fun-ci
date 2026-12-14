# frozen_string_literal: true

require "fileutils"
require_relative "../leftover"
require_relative "../own_entries"
require_relative "../size"
require_relative "../../pipeline/stage_dir_owner"

module FunCi
  module Leftovers
    module Kinds
      # A stage's folder under `stages/`, a leftover once the process it is
      # named for is gone (acceptance-tests.md, AT-14.6), by the rule
      # Pipeline::StageDir.create removes them with.
      class StageFolders
        # alive: whether a pid names a running process.
        def initialize(machine, alive: Pipeline::StageDirOwner.method(:alive?))
          @entries = OwnEntries.new(machine.state_dir)
          @alive = alive
        end

        def leftovers
          gone = @entries.stage_folders.select { |path| gone?(path) }
          gone.map { |path| leftover(path) }
        end

        # :in_use when a process took the pid again since the listing.
        def remove(leftover)
          return :in_use unless gone?(leftover.path)

          FileUtils.rm_rf(leftover.path)
          :removed
        end

        private

        def gone?(path) = Pipeline::StageDirOwner.gone?(File.basename(path), alive: @alive)

        def leftover(path)
          pid = File.basename(path)[Pipeline::StageDirOwner::NAME, 1]
          reason = "a stage's folder whose process #{pid} is gone"
          Leftover.new(kind: self, path: path, reason: reason, bytes: Size.of(path))
        end
      end
    end
  end
end
