# frozen_string_literal: true

require "fun_ci/jobs/folders"

# The git a project answers agent commands from, without running git: commits
# by SHA with their subjects, HEAD (the last commit made), the project's top
# directory, its repository (the git common directory), by default one of its
# own, and the jobs its commits hold: the scripts on disk less those named
# uncommitted, which no commit has.
class FakeGit
  attr_reader :toplevel, :repository

  def branch = "main"

  def initialize(toplevel, repository: File.join(toplevel, ".git"), uncommitted: [])
    @toplevel = toplevel
    @repository = repository
    @uncommitted = uncommitted.dup
    @subjects = {}
  end

  def commit(sha, subject) = @subjects[sha] = subject

  # A job whose script is on disk and in no commit.
  def leave_uncommitted(name) = @uncommitted << name

  def jobs(_rev) = FunCi::Jobs::Folders.new(@toplevel).jobs.reject { |job| @uncommitted.include?(job.name) }

  def resolve(rev)
    return @subjects.keys.last if rev == "HEAD"

    @subjects.keys.find { |sha| sha.start_with?(rev) }
  end

  def subject(sha) = @subjects.fetch(sha, "")
end
