# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/git_project"
require "fun_ci/agent/git"
require "fun_ci/pipeline/worktrees"

# What agent commands ask the project's git: which commit a revision names,
# its subject, the project's top directory, its repository and the jobs it holds.
class TestAgentGit < Minitest::Test
  def setup
    @project = GitProject.create
    @sha = @project.commit_empty("Add retry to fetch")
    @git = FunCi::Agent::Git.new(@project.dir)
  end

  def teardown = @project.remove

  # Trigger names it, as it does for the hooks, which pass the same "".
  def test_should_name_no_branch_when_head_is_detached
    @project.git("checkout", "--detach")

    assert_equal "", @git.branch
  end

  def test_should_resolve_head_to_its_full_sha
    assert_equal @sha, @git.resolve("HEAD")
  end

  def test_should_resolve_a_short_sha
    assert_equal @sha, @git.resolve(@sha[0, 7])
  end

  def test_should_resolve_nothing_git_does_not_know
    assert_nil @git.resolve("nosuch")
  end

  def test_should_read_a_commit_s_subject
    assert_equal "Add retry to fetch", @git.subject(@sha)
  end

  def test_should_find_the_top_directory_from_a_subdirectory
    Dir.mkdir(File.join(@project.dir, "sub"))

    assert_equal File.realpath(@project.dir), FunCi::Agent::Git.new(File.join(@project.dir, "sub")).toplevel
  end

  # The repository a trigger records a job's runs under, so an agent reads them.
  def test_should_name_the_repository_a_trigger_names_from_a_subdirectory
    Dir.mkdir(File.join(@project.dir, "sub"))

    assert_equal FunCi::Pipeline::Worktrees.new(@project.dir).repository,
                 FunCi::Agent::Git.new(File.join(@project.dir, "sub")).repository
  end

  # An agent runs from any folder of the project; the commit's .fun-ci/ is the project's.
  def test_should_list_the_jobs_head_holds_from_a_subfolder
    @project.write(".fun-ci/daily/held.sh", "#!/bin/sh\n", mode: 0o755)
    @project.commit("a job")
    @project.write(".fun-ci/daily/untracked.sh", "#!/bin/sh\n", mode: 0o755)
    Dir.mkdir(File.join(@project.dir, "sub"))

    assert_equal %w[held], FunCi::Agent::Git.new(File.join(@project.dir, "sub")).jobs("HEAD").map(&:name)
  end

  # The console asks of every project on its board, whether or not git still knows it.
  def test_should_list_a_directory_s_own_jobs_outside_a_repository
    Dir.mktmpdir do |dir|
      script = File.join(dir, ".fun-ci", "daily", "own.sh")
      FileUtils.mkdir_p(File.dirname(script))
      File.write(script, "#!/bin/sh\n")
      File.chmod(0o755, script)

      assert_equal %w[own], FunCi::Agent::Git.new(dir).jobs("HEAD").map(&:name)
    end
  end

  def test_should_name_no_repository_outside_one
    Dir.mktmpdir { |dir| assert_nil FunCi::Agent::Git.new(dir).repository }
  end
end
