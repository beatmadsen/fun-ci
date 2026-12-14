# frozen_string_literal: true

module FunCi
  module Jobs
    # A checkout a job is read and run from: the project's directory, and the
    # real path of its repository's git common directory, which every checkout
    # of the repository shares (Pipeline::Worktrees#repository), or nil when
    # git can't say. A job's runs belong to the repository, so it runs once a
    # period whichever checkout starts it (design.md, Daily and weekly jobs).
    Checkout = Data.define(:project, :repository)
  end
end
