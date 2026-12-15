# frozen_string_literal: true

# Counts the descriptors a test leaves open in its own process.
module OpenDescriptors
  # How many more descriptors this process has open after the block; with
  # the collector off, so it closes none the block left behind.
  def descriptors_left_by
    GC.start
    GC.disable
    before = Dir.children("/dev/fd").size
    yield
    Dir.children("/dev/fd").size - before
  ensure
    GC.enable
  end
end
