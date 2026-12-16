# frozen_string_literal: true

require_relative "../jobs/committed"
require_relative "../jobs/folders"

module FunCi
  module Setup
    # The job scripts in .fun-ci/ that HEAD doesn't hold as executable files,
    # as `fun-ci check`'s warnings: a job starts from a commit, so none runs
    # the job until the script is committed. Git is asked only inside a
    # repository, and a repository with no commit yet has nothing to compare.
    # A HEAD that holds nothing under .fun-ci/ has the working tree's jobs, as
    # a trigger does, so none is missing.
    class UncommittedJobs
      def initialize(project_root)
        @project_root = project_root
      end

      def warnings = missing.map { |job| warning(job) }

      private

      def missing
        return [] unless File.exist?(File.join(@project_root, ".git"))

        held = Jobs::Committed.new(@project_root).jobs("HEAD").map(&:name)
        Jobs::Folders.new(@project_root).jobs.reject { |job| held.include?(job.name) }
      end

      def warning(job)
        path = ".fun-ci/#{job.cadence}/#{File.basename(job.script)}"
        "#{path} is in no commit as an executable script, so no commit runs the job #{job.name}: commit it"
      end
    end
  end
end
