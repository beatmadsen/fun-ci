# frozen_string_literal: true

require "open3"
require_relative "../pipeline/git_environment"
require_relative "disk_scripts"
require_relative "folders"

module FunCi
  module Jobs
    # The jobs of a commit (acceptance-tests.md, 13.34): the executable scripts
    # in its own .fun-ci/daily/ and .fun-ci/weekly/, as Folders judges them.
    # A commit that holds nothing under .fun-ci/, or one git can't read, has
    # the project's own, as a run's stages do.
    class Committed
      # The scripts one `git ls-tree -r -z` of a commit's .fun-ci/ lists, each
      # directly in a cadence's folder. A link counts as executable: the job's
      # own check, in its worktree, decides whether it runs.
      class Tree
        ENTRY = %r{\A(?<mode>\d+) \S+ \S+\t\.fun-ci/(?<cadence>daily|weekly)/(?<file>[^/]+\.sh)\z}
        EXECUTABLE = %w[100755 120000].freeze

        def initialize(listing)
          @listing = listing
        end

        def scripts = @listing.split("\0").filter_map { |entry| script(ENTRY.match(entry)) }

        private

        def script(found)
          return unless found

          DiskScripts::Script.new(cadence: found[:cadence], file: found[:file],
                                  executable: EXECUTABLE.include?(found[:mode]))
        end
      end

      # What `git ls-tree` lists of the commit's .fun-ci/, its paths relative
      # to the project, or nil when git can't read the commit.
      def self.tree(project_root, rev)
        out, status = Open3.capture2(Pipeline::GitEnvironment::CLEAN, "git", "ls-tree", "-r", "-z", rev, "--",
                                     ".fun-ci/", chdir: project_root, err: File::NULL)
        out if status.success?
      end

      def initialize(project_root, runner: Committed.method(:tree))
        @project_root = project_root
        @runner = runner
      end

      # By name.
      def jobs(rev)
        listing = @runner.call(@project_root, rev)
        folders = listing.nil? || listing.empty? ? Folders.new(@project_root) : committed(listing)
        folders.jobs
      end

      private

      def committed(listing) = Folders.new(@project_root, Tree.new(listing))
    end
  end
end
