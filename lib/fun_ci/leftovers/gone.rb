# frozen_string_literal: true

require_relative "local_disk"

module FunCi
  module Leftovers
    # Whether something fun-ci keeps a trace of is gone (architecture.md,
    # State and its lifetimes), and the spans of disuse its rules count in.
    module Gone
      DAY = 86_400
      WEEK = 7 * DAY
      # Where removable disks are mounted: a path under one may be on a disk
      # away for now.
      MOUNT_ROOTS = %w[/Volumes /media /run/media /mnt].freeze

      # A path is gone when stat says it is missing, it is under no mount
      # root, and the nearest path above it that exists is a folder with
      # entries, not a link: an empty folder may be a mount point whose disk
      # is away, and a dangling link may lead to one. A path that can't be
      # read, or whose nearest folder can't be, is never gone.
      def self.path?(path, disk: LocalDisk)
        return false if MOUNT_ROOTS.any? { |root| path.start_with?("#{root}/") }

        missing?(path, disk) && settled?(nearest(path, disk), disk)
      rescue SystemCallError
        false
      end

      # Only ENOENT says missing; any other error raises.
      def self.missing?(path, disk)
        disk.stat(path)
        false
      rescue Errno::ENOENT
        true
      end

      # The nearest path, the path itself first, that lstat finds, with its stat.
      def self.nearest(path, disk)
        [path, disk.lstat(path)]
      rescue Errno::ENOENT
        parent = File.dirname(path)
        raise if parent == path

        nearest(parent, disk)
      end

      def self.settled?((path, stat), disk) = stat.directory? && !disk.empty?(path)
      private_class_method :missing?, :nearest, :settled?
    end
  end
end
