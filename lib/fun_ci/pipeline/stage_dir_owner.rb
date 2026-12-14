# frozen_string_literal: true

module FunCi
  module Pipeline
    # The process a stage's folder is named for (`<pid>-<random>`, made by
    # StageDir.create), and whether the folder outlived it. StageDir.create
    # removes such folders as the next stage starts; Leftovers::Kinds::StageFolders
    # lists them.
    module StageDirOwner
      NAME = /\A(\d+)-/

      # Whether a folder named +name+ belongs to a process that is gone;
      # alive answers whether a pid names a running process.
      def self.gone?(name, alive: method(:alive?))
        pid = name[NAME, 1]
        !pid.nil? && !alive.call(pid.to_i)
      end

      # A process we may not signal runs, as another user's.
      def self.alive?(pid)
        Process.kill(0, pid)
        true
      rescue Errno::ESRCH
        false
      rescue Errno::EPERM
        true
      end
    end
  end
end
