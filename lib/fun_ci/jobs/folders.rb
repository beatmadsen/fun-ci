# frozen_string_literal: true

require_relative "disk_scripts"
require_relative "job"

module FunCi
  module Jobs
    # The jobs a project keeps in .fun-ci/daily/ and .fun-ci/weekly/: each
    # executable `<name>.sh`. A script that can't run, or a name in both
    # folders, is no job; #errors says why, for `fun-ci check`.
    class Folders
      CADENCES = Job::PERIODS.keys
      # A name a command line keeps whole, since agents paste it: fun-ci why --job NAME.
      NAME = /\A[A-Za-z0-9._-]+\z/

      # `listing` answers `scripts`: entries of cadence, file name and
      # whether it is executable (DiskScripts, the working tree's, by default).
      def initialize(project_root, listing = DiskScripts.new(project_root))
        @project_root = project_root
        @listing = listing
      end

      # By name.
      def jobs
        all = scripts
        twice = twice(all)
        all.select { |script| script.executable && NAME.match?(script.name) && !twice.include?(script.name) }
           .sort_by(&:name).map { |script| job(script) }
      end

      def errors
        all = scripts
        all.reject(&:executable).map { |script| "#{path(script)} is not executable" } +
          all.reject { |script| NAME.match?(script.name) }.map { |script| misnamed(script) } +
          twice(all).map { |name| "the job #{name} is in both .fun-ci/daily/ and .fun-ci/weekly/: rename one" }
      end

      private

      def job(script)
        Job.new(name: script.name, cadence: script.cadence, script: File.join(@project_root, path(script)))
      end

      def path(script) = ".fun-ci/#{script.cadence}/#{script.file}"

      def misnamed(script)
        "the job '#{script.name}' needs a name of letters, digits, '.', '_' and '-': rename #{path(script)}"
      end

      def twice(all) = all.group_by(&:name).select { |_, found| found.size > 1 }.keys.sort

      def scripts = @listing.scripts
    end
  end
end
