# frozen_string_literal: true

# A process's exit status as a test hands it to code that reads one.
FakeStatus = Data.define(:success?, :exitstatus, :termsig) do
  def initialize(**fields) = super(termsig: nil, **fields)
end
