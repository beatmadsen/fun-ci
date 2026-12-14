# frozen_string_literal: true

require "fileutils"
require_relative "worktrees"

module FunCi
  module Pipeline
    # The file `repository` in a project folder under the state directory,
    # naming the git common directory the folder is for (architecture.md,
    # State and its lifetimes), so a folder whose repository is gone can be
    # told from one in use. The folder's name is made from that path
    # (Worktrees.folder_name), so a record that doesn't match it is ignored.
    module RepositoryRecord
      NAME = "repository"

      # Makes the folder and names +repository+ in it, unless it already does.
      # Written in place, with no temporary file that a killed process would
      # leave in the folder: a record torn by a kill or read half written names
      # no repository the folder is named for, so #read ignores it and the
      # next writer, finding it different, writes it whole.
      def self.write(folder, repository)
        path = File.join(folder, NAME)
        content = "#{repository}\n"
        return if contents(path) == content

        FileUtils.mkdir_p(folder)
        File.write(path, content)
      end

      # The repository the folder's record names, or nil when it has none
      # that the folder is named for.
      def self.read(folder)
        repository = contents(File.join(folder, NAME))&.chomp
        repository if repository && Worktrees.folder_name(repository) == File.basename(folder)
      end

      def self.contents(path)
        File.read(path)
      rescue Errno::ENOENT
        nil
      end
      private_class_method :contents
    end
  end
end
