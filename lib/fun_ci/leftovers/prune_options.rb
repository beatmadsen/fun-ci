# frozen_string_literal: true

require "optparse"

module FunCi
  module Leftovers
    # The arguments of `fun-ci prune [--leftovers] [--dry-run]`: none, for this
    # project's worktrees; --leftovers, to remove the machine's leftovers; or
    # both, to list them.
    module PruneOptions
      class Invalid < StandardError; end

      Parsed = Data.define(:leftovers, :dry_run)
      DRY_RUN_ALONE = "takes --dry-run only with --leftovers"

      def self.parse(args)
        values = { leftovers: false, dry_run: false }
        left = parser(values).parse(args)
        raise Invalid, "takes no #{left.join(" ")}" if left.any?
        raise Invalid, DRY_RUN_ALONE if values[:dry_run] && !values[:leftovers]

        Parsed.new(**values)
      rescue OptionParser::ParseError => e
        raise Invalid, e.message
      end

      # Long options only, without OptionParser's own --help and --version.
      def self.parser(values)
        parser = OptionParser.new
        parser.base.long.clear
        parser.on("--leftovers") { values[:leftovers] = true }
        parser.on("--dry-run") { values[:dry_run] = true }
        parser
      end
      private_class_method :parser
    end
  end
end
