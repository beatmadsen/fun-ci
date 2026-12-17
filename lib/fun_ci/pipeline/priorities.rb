# frozen_string_literal: true

module FunCi
  module Pipeline
    # What a daily or weekly job and the slow suite are started under, so
    # they give way to the stages a push waits for: each a prefix of the
    # command a stage's shell execs, or "" for none. On macOS nice barely
    # moves the scheduler, and a QoS clamp of utility lets jobs and the slow
    # suite have every idle core yet yield to the stages; the clamp is the
    # only tier below, so there the slow suite shares with a running job.
    # Elsewhere nice does it, and puts the slow suite ahead of the jobs too.
    Priorities = Data.define(:job, :slow)

    class Priorities
      MACOS = new(job: "taskpolicy -c utility ", slow: "taskpolicy -c utility ")
      OTHER = new(job: "nice -n 19 ", slow: "nice -n 10 ")
      # fun-ci's own priority, for both.
      NONE = new(job: "", slow: "")

      # platform: as RUBY_PLATFORM names it.
      def self.for(platform) = platform.include?("darwin") ? MACOS : OTHER
    end
  end
end
