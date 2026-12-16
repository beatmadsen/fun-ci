# frozen_string_literal: true

require_relative "../../test_helper"
require "open3"

# Mutineer copies each forked child's output through a thread that hides
# database passwords, and the boot file takes that copier out before the
# first fork (test/mutation_boot.rb says why). A stand-in for mutineer's
# filter says whether the boot took it out, so this runs on every Ruby.
class TestMutationBootOutput < Minitest::Test
  ROOT = File.expand_path("../../..", __dir__)
  STAND_IN = 'module Mutineer; module OutputFilter; def self.uninstall = print("filter taken out"); end; end'
  BOOT = "require #{File.join(ROOT, "test/mutation_boot").inspect}".freeze

  def test_should_take_mutineers_output_filter_out_when_it_boots
    output, status = Open3.capture2e(RbConfig.ruby, "-I#{ROOT}/lib", "-I#{ROOT}/test", "-e", STAND_IN, "-e", BOOT)

    assert_equal ["filter taken out", true], [output, status.success?]
  end
end
