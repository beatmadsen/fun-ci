# frozen_string_literal: true

require_relative "job"

module FunCi
  module Jobs
    # The scripts a project's working tree keeps in .fun-ci/daily/ and
    # .fun-ci/weekly/, read from the disk when asked. Folders judges them; any
    # other listing (a commit's) answers the same `scripts`.
    class DiskScripts
      # One `*.sh` file in a cadence's folder, and whether it can run.
      Script = Data.define(:cadence, :file, :executable) do
        def name = File.basename(file, ".sh")
      end

      CADENCES = Job::PERIODS.keys

      def initialize(project_root)
        @fun_ci_dir = File.join(project_root, ".fun-ci")
      end

      def scripts = CADENCES.flat_map { |cadence| in_folder(cadence) }

      private

      def in_folder(cadence)
        folder = File.join(@fun_ci_dir, cadence)
        Dir.glob("*.sh", base: folder).map do |file|
          Script.new(cadence: cadence, file: file, executable: File.executable?(File.join(folder, file)))
        end
      end
    end
  end
end
