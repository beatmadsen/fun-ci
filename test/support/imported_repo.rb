# frozen_string_literal: true

require "open3"
require "tmpdir"
require "fileutils"

# A repository whose history one `git fast-import` writes, for process tests
# that read history and never fetch: two git processes in all, where
# TrunkRepos and GitProject start several for each commit.
class ImportedRepo
  IDENTITY = "fun-ci test <test@example.invalid>"

  attr_reader :dir

  def self.create = new(Dir.mktmpdir("imported-repo")).tap { |repo| repo.git("init", "-q", "-b", "main") }

  def initialize(dir)
    @dir = dir
    @stream = +""
  end

  # Adds a commit of these files to ref, made at a Unix time; from names the
  # ref it follows when ref is new (with none, a root commit).
  def commit(ref, files, at:, from: nil)
    @stream << "commit #{ref}\ncommitter #{IDENTITY} #{at} +0000\n#{data("commit")}#{from && "from #{from}\n"}"
    files.each { |path, content| @stream << "M 644 inline #{path}\n#{data(content)}" }
    @stream << "\n"
    self
  end

  # Writes the commits added, each ref they move logged as moved at a Unix time
  # (git logs only refs under refs/heads/ and refs/remotes/).
  def import(moved_at:)
    mover = { "GIT_COMMITTER_NAME" => "fun-ci test", "GIT_COMMITTER_EMAIL" => "test@example.invalid",
              "GIT_COMMITTER_DATE" => "#{moved_at} +0000" }
    git("fast-import", "--quiet", stdin: @stream, env: mover)
  end

  def git(*args, stdin: "", env: {})
    output, status = Open3.capture2e(env, "git", *args, stdin_data: stdin, chdir: @dir)
    raise "git #{args.join(" ")} failed: #{output}" unless status.success?

    output
  end

  def remove = FileUtils.rm_rf(@dir)

  private

  def data(content) = "data #{content.bytesize}\n#{content}\n"
end
