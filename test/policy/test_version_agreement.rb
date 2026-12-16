# frozen_string_literal: true

require_relative "../test_helper"
require_relative "../../lib/fun_ci/version"

# One version is written in six places, and a release that misses one ships a
# gem, a crate or a lockfile that disagrees with the rest. The gem's constant
# is the source; each other place is read as the tool that writes it does.
class TestVersionAgreement < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)
  MANIFEST = File.read(File.join(ROOT, "renderer/Cargo.toml"))
  CARGO_LOCK = File.read(File.join(ROOT, "renderer/Cargo.lock"))
  GEMFILE_LOCK = File.read(File.join(ROOT, "Gemfile.lock"))
  CHANGELOG = File.read(File.join(ROOT, "CHANGELOG.md"))

  def test_should_give_the_renderer_crate_the_gem_s_version
    assert_equal FunCi::VERSION, MANIFEST[/^version = "(.+)"$/, 1]
  end

  def test_should_give_the_renderer_s_lockfile_entry_the_gem_s_version
    assert_equal FunCi::VERSION, CARGO_LOCK[/^name = "fun-ci-renderer"\nversion = "(.+)"$/, 1]
  end

  def test_should_give_the_gemfile_lock_s_path_entry_the_gem_s_version
    assert_equal FunCi::VERSION, GEMFILE_LOCK[/^    fun_ci \((.+)\)$/, 1]
  end

  def test_should_give_the_gemfile_lock_s_checksum_entry_the_gem_s_version
    assert_equal FunCi::VERSION, GEMFILE_LOCK[/^  fun_ci \((.+)\)$/, 1]
  end

  def test_should_head_the_changelog_s_newest_release_with_the_gem_s_version
    assert_equal FunCi::VERSION, CHANGELOG[/^## \[(\d+\.\d+\.\d+)\] - \d{4}-\d{2}-\d{2}$/, 1]
  end
end
