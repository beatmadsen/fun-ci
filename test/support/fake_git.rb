# frozen_string_literal: true

# The git a project answers agent commands from, without running git: commits
# by SHA with their subjects, HEAD, the project's top directory and its
# repository (the git common directory), by default one of its own.
class FakeGit
  attr_reader :toplevel, :repository

  def branch = "main"

  def initialize(toplevel, repository: File.join(toplevel, ".git"))
    @toplevel = toplevel
    @repository = repository
    @subjects = {}
    @head = nil
  end

  def commit(sha, subject)
    @subjects[sha] = subject
    @head = sha
  end

  def resolve(rev)
    return @head if rev == "HEAD"

    @subjects.keys.find { |sha| sha.start_with?(rev) }
  end

  def subject(sha) = @subjects.fetch(sha, "")
end
