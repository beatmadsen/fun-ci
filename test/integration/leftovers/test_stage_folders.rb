# frozen_string_literal: true

require_relative "../../test_helper"
require "fun_ci/leftovers/kinds/stage_folders"
require "fun_ci/leftovers/machine"

# A stage's folder, `stages/<pid>-*`, is a leftover once its process is gone
# (acceptance-tests.md, AT-14.6).
class TestStageFolders < Minitest::Test
  GONE = 4001
  LIVING = 4002

  def setup
    @state = Dir.mktmpdir("state")
    @living = [LIVING]
  end

  def teardown = FileUtils.rm_rf(@state)

  def test_should_list_the_folder_of_a_process_that_is_gone
    folder = stage_folder("#{GONE}-abc")

    assert_equal [folder], leftovers.map(&:path)
  end

  def test_should_not_list_the_folder_of_a_living_process
    stage_folder("#{LIVING}-abc")

    assert_empty leftovers
  end

  def test_should_not_list_an_entry_not_named_for_a_process
    stage_folder("notes")

    assert_empty leftovers
  end

  def test_should_say_which_process_is_gone
    stage_folder("#{GONE}-abc")

    assert_equal "a stage's folder whose process #{GONE} is gone", leftovers.first.reason
  end

  def test_should_count_what_the_folder_holds_in_its_size
    File.write(File.join(stage_folder("#{GONE}-abc"), "output.log"), "x" * 20_000)

    assert_operator leftovers.first.bytes, :>=, 20_000
  end

  def test_should_remove_the_folder_of_a_process_that_is_gone
    folder = stage_folder("#{GONE}-abc")
    kind.remove(kind.leftovers.first)

    refute_path_exists folder
  end

  # A new process may take the pid between the listing and the removal.
  def test_should_keep_a_folder_whose_pid_names_a_process_again
    folder = stage_folder("#{GONE}-abc")
    leftover = kind.leftovers.first
    @living << GONE

    assert_equal [:in_use, true], [kind.remove(leftover), File.directory?(folder)]
  end

  private

  def stage_folder(name) = File.join(@state, "stages", name).tap { |path| FileUtils.mkdir_p(path) }

  def leftovers = kind.leftovers

  def kind
    machine = FunCi::Leftovers::Machine.new(state_dir: @state, db: nil, now: Time.now)
    FunCi::Leftovers::Kinds::StageFolders.new(machine, alive: ->(pid) { @living.include?(pid) })
  end
end
