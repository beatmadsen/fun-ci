# frozen_string_literal: true

require_relative "../jobs/checkout"
require_relative "../agent/git"

module FunCi
  module Console
    # Each board project as a Jobs::Checkout, whose job runs the console
    # shows: its repository is asked of the project's git once a console
    # session, as a checkout's repository doesn't change while it is there.
    # A project whose directory is gone has none. `git` makes the git of a
    # directory (Agent::Git; FakeGit in tests).
    class CheckoutLookup
      def initialize(git: ->(dir) { Agent::Git.new(dir) })
        @git = git
        @repositories = {}
      end

      def of(project)
        @repositories[project] = repository(project) unless @repositories.key?(project)
        Jobs::Checkout.new(project: project, repository: @repositories[project])
      end

      private

      def repository(project) = File.directory?(project) ? @git.call(project).repository : nil
    end
  end
end
