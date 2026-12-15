# frozen_string_literal: true

require "io/nonblock"

# A FIFO a process writes a line to, for a test to wait on. On macOS a reader
# waiting for a FIFO's end of file can miss it and wait for ever, whether the
# last writer closed it or died: under load, about 1 in 400 such waits did.
# A wait for data never missed. So this FIFO's reader is open from the
# moment it is made, without blocking, and holds a write end of its own, so
# the FIFO never ends: a writer's open never waits for the test, and the
# test waits for the line itself.
class Fifo
  attr_reader :path

  # Makes the FIFO at `path` and opens it.
  def self.make(path) = new(path).tap { File.mkfifo(path) }.tap(&:open)

  # Makes the FIFO at `path`, yields it, and closes it however the block ends.
  def self.open(path)
    fifo = make(path)
    yield fifo
  ensure
    fifo&.close
  end

  def initialize(path)
    @path = path
  end

  def open
    @reader = File.open(path, File::RDONLY | File::NONBLOCK)
    @held = File.open(path, File::WRONLY)
    @reader.nonblock = false
  end

  # Blocks until a whole line has been written; wrap it in a deadline.
  def line = @reader.gets

  def close = [@reader, @held].each(&:close)
end
