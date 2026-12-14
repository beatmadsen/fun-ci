# frozen_string_literal: true

module FunCi
  module Leftovers
    # How much disk a leftover takes, as `du -h` gives it (acceptance-tests.md,
    # AT-14.4): the blocks `lstat` reports, never following a link.
    module Size
      BLOCK = 512
      UNITS = %w[B K M G T P E].freeze

      # The bytes on disk of +path+ and everything under it; nothing for a
      # path gone meanwhile.
      def self.of(path)
        stat = File.lstat(path)
        own = stat.blocks * BLOCK
        return own unless stat.directory?

        own + Dir.children(path).sum { |name| of(File.join(path, name)) }
      rescue Errno::ENOENT
        0
      end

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
