# frozen_string_literal: true

module FunCi
  module Leftovers
    # How much disk a leftover takes, as `du -h` gives it (acceptance-tests.md,
    # AT-14.4): the blocks `lstat` reports, never following a link, and a file
    # with several hard links once, however many names it has in the tree.
    module Size
      BLOCK = 512
      UNITS = %w[B K M G T P E].freeze

      # The bytes on disk of +path+ and everything under it; nothing for a
      # path gone meanwhile.
      def self.of(path) = counted(path, Set.new)

      # +seen+ holds the device and inode of each hard-linked file already counted.
      def self.counted(path, seen)
        stat = File.lstat(path)
        own = own_blocks(stat, seen)
        return own unless stat.directory?

        own + Dir.children(path).sum { |name| counted(File.join(path, name), seen) }
      rescue Errno::ENOENT
        0
      end

      # A directory's link count says how many folders it has, not how many
      # names; it is met once, so it counts as any file met for the first time.
      def self.own_blocks(stat, seen)
        counts = stat.nlink == 1 || seen.add?([stat.dev, stat.ino])
        counts ? stat.blocks * BLOCK : 0
      end
      private_class_method :counted, :own_blocks

      def self.words(bytes) = Scaled.of(bytes).words

      # A count of bytes divided by 1024 until it fits in three digits, the
      # way du -h does it (FreeBSD's humanize_number, five columns).
      Scaled = Data.define(:quotient, :remainder, :scale)

      # Methods reopened rather than in Data.define's block, which mutineer
      # would attribute to the module.
      class Scaled
        def self.of(bytes)
          scaled = new(quotient: bytes, remainder: 0, scale: 0)
          scaled = scaled.divided while scaled.too_wide?
          scaled
        end

        def too_wide? = quotient >= 1000 || (quotient == 999 && remainder >= 512)
        def divided = Scaled.new(*quotient.divmod(1024), scale + 1)
        def words = decimal? ? with_tenths : "#{quotient + ((remainder + 512) / 1024)}#{UNITS[scale]}"

        private

        def decimal? = scale.positive? && (quotient < 9 || (quotient == 9 && remainder < 973))

        def with_tenths
          tenths = ((remainder * 10) + 512) / 1024
          "#{quotient + (tenths / 10)}.#{tenths % 10}#{UNITS[scale]}"
        end
      end
    end
  end
end
