# frozen_string_literal: true

require_relative "../evidence/document"

module FunCi
  module Agent
    # A stage's evidence as text: why it never ran, if it didn't, its other
    # facts, its failures, each with its whole message, each excerpt under its
    # title, each naming the extractor that found it, then the problems
    # extractors had.
    module EvidenceText
      def self.lines(document)
        unrun(document.unrun_reason) + facts(document.facts) + failures(document.failures) +
          document.excerpts.flat_map { |excerpt| excerpt(excerpt) } + problems(document.problems)
      end

      def self.unrun(reason) = reason ? ["", "It didn't run: #{reason}"] : []

      def self.facts(facts)
        shown = facts.reject { |fact| fact[:name] == Evidence::Document::NOT_RUN }
        shown.empty? ? [] : ["", "Facts:", *shown.map { |fact| "  #{fact[:name]}: #{fact[:value]}" }]
      end

      def self.problems(problems)
        return [] if problems.empty?

        lines = problems.map { |problem| "  #{problem[:extractor]}: #{problem[:message]}" }
        ["", "Problems collecting the evidence:", *lines]
      end

      def self.failures(failures)
        failures.group_by { |failure| failure[:extractor] }.flat_map do |extractor, found|
          ["", "Failures, from #{extractor}:", *found.flat_map { |failure| failure(failure) }]
        end
      end

      def self.failure(failure)
        place = failure[:file] ? "#{failure[:file]}:#{failure[:line]}  #{failure[:test]}" : failure[:test]
        ["  #{place}", *indented(failure[:message], "    "), *own_output(failure[:output])]
      end

      def self.own_output(output) = output.to_s.empty? ? [] : ["    Output:", *indented(output, "      ")]
      def self.indented(text, margin) = text.to_s.lines(chomp: true).map { |line| "#{margin}#{line}" }

      def self.excerpt(excerpt)
        place = excerpt[:location] == "output" ? "" : " (#{excerpt[:location]})"
        ["", "#{excerpt[:title]}#{place}, from #{excerpt[:extractor]}:", *excerpt[:lines].map { |line| "  #{line}" }]
      end
      private_class_method :unrun, :facts, :problems, :failures, :failure, :own_output, :indented, :excerpt
    end
  end
end
