# frozen_string_literal: true

require "fun_ci/jobs/checkout"

# A project as a checkout of a repository of its own, for tests of daily and
# weekly jobs; a test of two checkouts of one repository names it.
module JobCheckout
  def self.of(project, repository: File.join(project, ".git"))
    FunCi::Jobs::Checkout.new(project: project, repository: repository)
  end
end
