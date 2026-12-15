# frozen_string_literal: true

require_relative "size"
require_relative "../persistence/leftover_sweeps"

module FunCi
  module Leftovers
    # How fun-ci says how the last daily cleanup went (acceptance-tests.md,
    # AT-14.4, AT-14.19): the dry run's last line, and the warning a
    # background trigger prints when it finds the cleanup due again after one
    # that kept an error or didn't finish, so at most once a day.
    module CleanupWording
      LINE = "Last daily cleanup: "
      WARNING = "fun-ci: the last daily cleanup"

      # last: LeftoverSweeps#last's, nil when none was claimed.
      def self.line(last)
        return "#{LINE}none yet" if last.nil?
        return "#{LINE}claimed #{at(last.claimed_at)}, not finished" if last.tally.nil?

        "#{LINE}#{at(last.finished_at)}, removed #{Size.words(last.tally.removed)}#{errors_after_comma(last.tally)}"
      end

      # sweeps: a LeftoverSweeps. nil when there is nothing to warn of.
      def self.warning(sweeps, now)
        due = sweeps.due?(now)
        last = due ? sweeps.last : nil
        return nil if last.nil?
        return "#{WARNING}, claimed #{at(last.claimed_at)}, didn't finish" if last.tally.nil?

        "#{WARNING} kept #{errors(last.tally)}" if last.tally.errors.positive?
      end

      def self.at(time) = time.strftime("%Y-%m-%d %H:%M")
      def self.errors_after_comma(tally) = tally.errors.zero? ? "" : ", #{errors(tally)}"

      def self.errors(tally)
        tally.errors == 1 ? "1 error: #{tally.error}" : "#{tally.errors} errors, the first: #{tally.error}"
      end
      private_class_method :at, :errors_after_comma, :errors
    end
  end
end
