# frozen_string_literal: true

require "optparse"

module FunCi
  module Leftovers
    # The arguments of `fun-ci prune [--leftovers] [--dry-run]`: none, for this
    # project's worktrees, or both, to list the machine's leftovers.
    module PruneOptions
      class Invalid < StandardError; end

      Parsed = Data.define(:leftovers, :dry_run)
      TOGETHER = "takes --leftovers and --dry-run together, or neither"

      def self.parse(args)
        values = { leftovers: false, dry_run: false }
        left = parser(values).parse(args)
        raise Invalid, "takes no #{left.join(" ")}" if left.any?
        raise Invalid, TOGETHER unless values[:leftovers] == values[:dry_run]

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
