# frozen_string_literal: true

require "optparse"

module FunCi
  module Leftovers
    # The arguments of `fun-ci prune [--dry-run]` and of `fun-ci prune --leftovers
    # [--dry-run | --daily]`: none, to remove fun-ci's entries for this project;
    # --leftovers, for the machine's leftovers instead; --dry-run, to list what
    # either would remove; --daily, with --leftovers, for the daily cleanup.
    module PruneOptions
      class Invalid < StandardError; end

      Parsed = Data.define(:leftovers, :dry_run, :daily)
      DAILY_OR_DRY_RUN = "takes --daily or --dry-run, not both"
      DAILY_ALONE = "takes --daily only with --leftovers"

      def self.parse(args)
        values = { leftovers: false, dry_run: false, daily: false }
        left = parser(values).parse(args)
        refuse(left, values)
        Parsed.new(**values)
      rescue OptionParser::ParseError => e
        raise Invalid, e.message
      end

      def self.refuse(left, values)
        raise Invalid, "takes no #{left.join(" ")}" if left.any?
        raise Invalid, DAILY_OR_DRY_RUN if values[:daily] && values[:dry_run]
        raise Invalid, DAILY_ALONE if values[:daily] && !values[:leftovers]
      end

      # Long options only, without OptionParser's own --help and --version.
      def self.parser(values)
        parser = OptionParser.new
        parser.base.long.clear
        parser.on("--leftovers") { values[:leftovers] = true }
        parser.on("--dry-run") { values[:dry_run] = true }
        parser.on("--daily") { values[:daily] = true }
        parser
      end
      private_class_method :parser, :refuse
    end
  end
end
