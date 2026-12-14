# frozen_string_literal: true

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

      # A path is gone when it is missing and could not be on an unmounted disk.
      def self.path?(path, exist: File.method(:exist?))
        !exist.call(path) && MOUNT_ROOTS.none? { |root| path.start_with?("#{root}/") }
      end
    end
  end
end
