# frozen_string_literal: true

require "delegate"

# A project's git (FakeGit) that notes each revision its jobs are asked for,
# in `revs`, which the test hands in and reads.
class NotingGit < SimpleDelegator
  def initialize(git, revs)
    super(git)
    @revs = revs
  end

  def jobs(rev)
    @revs << rev
    super
  end
end
