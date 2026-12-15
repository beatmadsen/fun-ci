# frozen_string_literal: true

require_relative "local_disk"

module FunCi
  module Leftovers
    # Where fun-ci before 2.4 kept its folder, `<git common dir>/fun-ci/`, and
    # whether the folder there is that one (acceptance-tests.md, AT-14.14): a
    # folder, not a link, and no checkout. A bare repository that holds its
    # worktrees may hold one named fun-ci there, with a `.git` at its top.
    module LegacyPlace
      NAME = "fun-ci"

      def self.path(repository) = File.join(repository, NAME)

      # A folder there that can't be read is not taken for fun-ci's.
      def self.fun_ci_s?(repository, disk: LocalDisk)
        root = path(repository)
        disk.lstat(root).directory? && !present?(File.join(root, ".git"), disk)
      rescue SystemCallError
        false
      end

      def self.present?(path, disk)
        disk.lstat(path)
        true
      rescue Errno::ENOENT
        false
      end
      private_class_method :present?
    end
  end
end
