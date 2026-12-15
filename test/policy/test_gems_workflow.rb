# frozen_string_literal: true

require_relative "../test_helper"
require "yaml"

# AT-4.2: CI builds the platform gem for each of the five targets
# architecture.md names, installs each into an empty GEM_HOME and runs it,
# and does the same for the plain gem, which has no renderer. AT-4.3: the
# renderer crate packages as crates.io would take it, and a renderer
# installed with cargo is the one the plain gem finds. The renderer in each
# glibc gem asks for no newer glibc than its floor, and every job runs on
# Ubuntu 24.04 or macOS 15.
class TestGemsWorkflow < Minitest::Test
  WORKFLOW = File.expand_path("../../.github/workflows/gems.yml", __dir__)
  PLATFORMS = %w[aarch64-linux arm64-darwin x86_64-darwin x86_64-linux x86_64-linux-musl].freeze
  GLIBC_CHECK = "ruby script/glibc_floor.rb renderer/target/${{ matrix.target }}/release/fun-ci-renderer " \
                "${{ matrix.glibc }}"

  def test_should_build_a_gem_for_each_of_the_five_platforms
    assert_equal PLATFORMS, builds.map { |build| build["platform"] }.sort
  end

  def test_should_build_each_platform_gem_with_the_gem_script
    assert(commands("platform").any? { |command| command.include?("script/platform_gem.rb ${{ matrix.platform }}") })
  end

  def test_should_smoke_test_every_platform_gem_it_builds
    smoked = (commands("platform") + commands("musl-smoke")).grep(%r{script/smoke-platform-gem\.sh}).size

    assert_equal 2, smoked
  end

  def test_should_smoke_the_musl_gem_on_a_musl_ruby
    assert_match(/alpine/, jobs.dig("musl-smoke", "container"))
  end

  def test_should_check_the_plain_gem_says_how_to_get_a_renderer
    assert(commands("plain").any? { |command| command.match?(%r{script/smoke-platform-gem\.sh .* none}) })
  end

  def test_should_hold_each_glibc_renderer_to_the_glibc_floor
    floors = builds.select { |build| build.key?("glibc") }.to_h { |build| [build["target"], build["glibc"]] }

    assert_equal({ "x86_64-unknown-linux-gnu" => "2.34", "aarch64-unknown-linux-gnu" => "2.34" }, floors)
  end

  def test_should_check_the_glibc_floor_of_the_renderer_it_built
    check = { "if" => "matrix.glibc", "run" => GLIBC_CHECK }

    assert_includes jobs.dig("platform", "steps"), check
  end

  def test_should_run_every_job_on_the_ubuntu_and_macos_images_chosen
    assert_equal %w[macos-15 macos-15-intel ubuntu-24.04 ubuntu-24.04-arm], runners
  end

  def test_should_package_the_renderer_crate_as_crates_io_would_take_it
    assert_includes commands("cargo-install"), "cargo publish --dry-run --locked --manifest-path renderer/Cargo.toml"
  end

  def test_should_build_the_renderer_crate_with_the_oldest_rust_it_says_it_builds_with
    assert_includes commands("crate-msrv"), 'cargo +"$MSRV" build --locked --manifest-path renderer/Cargo.toml'
  end

  def test_should_take_that_rust_from_the_crate_s_own_rust_version
    assert(commands("crate-msrv").any? { |command| command.include?("rust-version") && command.include?("MSRV=") })
  end

  def test_should_find_a_renderer_installed_with_cargo_from_the_plain_gem
    assert(commands("cargo-install").any? { |command| command.match?(%r{script/smoke-platform-gem\.sh .* path}) })
  end

  private

  def workflow = YAML.safe_load_file(WORKFLOW)
  def jobs = workflow.fetch("jobs")
  def builds = jobs.dig("platform", "strategy", "matrix", "include")
  def commands(job) = Array(jobs.dig(job, "steps")).filter_map { |step| step["run"] }
  def runners = (job_runners + builds.map { |build| build["runner"] }).uniq.sort
  def job_runners = jobs.values.map { |job| job["runs-on"] }.grep_v(/matrix/)
end
