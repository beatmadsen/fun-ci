# frozen_string_literal: true

require_relative "../test_helper"
require "fun_ci/pipeline/repository_record"
require "digest"

# The file in a project folder that names its repository (architecture.md,
# State and its lifetimes), so fun-ci can tell a folder whose repository is
# gone. Trusted only when the folder is named for it.
class TestRepositoryRecord < Minitest::Test
  REPOSITORY = "/Users/someone/code/app/.git"
  OTHER = "/Users/someone/code/other/.git"
  LONG_AGO = Time.at(1_700_000_000)

  def setup
    @state = Dir.mktmpdir("state")
    @folder = File.join(@state, "projects", "app-#{Digest::SHA256.hexdigest(REPOSITORY)[0, 12]}")
  end

  def teardown = FileUtils.rm_rf(@state)

  def test_should_name_the_repository_in_a_folder_not_yet_made
    FunCi::Pipeline::RepositoryRecord.write(@folder, REPOSITORY)

    assert_equal "#{REPOSITORY}\n", File.read(File.join(@folder, "repository"))
  end

  def test_should_leave_a_record_that_already_names_the_repository_unwritten
    record(REPOSITORY)
    File.utime(LONG_AGO, LONG_AGO, File.join(@folder, "repository"))
    FunCi::Pipeline::RepositoryRecord.write(@folder, REPOSITORY)

    assert_equal LONG_AGO, File.mtime(File.join(@folder, "repository"))
  end

  # A process killed mid-write leaves part of a path, which names no
  # repository the folder is named for.
  def test_should_rewrite_a_torn_record_whole
    record(REPOSITORY[0, 9])
    FunCi::Pipeline::RepositoryRecord.write(@folder, REPOSITORY)

    assert_equal "#{REPOSITORY}\n", File.read(File.join(@folder, "repository"))
  end

  def test_should_rewrite_a_record_that_names_another_repository
    record(OTHER)
    FunCi::Pipeline::RepositoryRecord.write(@folder, REPOSITORY)

    assert_equal "#{REPOSITORY}\n", File.read(File.join(@folder, "repository"))
  end

  def test_should_read_the_repository_a_folder_is_named_for
    record(REPOSITORY)

    assert_equal REPOSITORY, FunCi::Pipeline::RepositoryRecord.read(@folder)
  end

  def test_should_ignore_a_record_of_a_repository_the_folder_is_not_named_for
    record(OTHER)

    assert_nil FunCi::Pipeline::RepositoryRecord.read(@folder)
  end

  def test_should_read_nothing_from_a_folder_without_a_record
    FileUtils.mkdir_p(@folder)

    assert_nil FunCi::Pipeline::RepositoryRecord.read(@folder)
  end

  private

  def record(repository)
    FileUtils.mkdir_p(@folder)
    File.write(File.join(@folder, "repository"), "#{repository}\n")
  end
end
