# frozen_string_literal: true

require "fileutils"
require "time"

module FunCi
  module Console
    # The project's .fun-ci/console.log, where the console notes what the
    # renderer got wrong: the terminal is the renderer's, so stderr would
    # draw over it. A .gitignore beside it, unless the project has one there,
    # keeps the log out of the project's commits.
    class ConsoleLog
      LIMIT = 1024 * 1024

      attr_reader :path

      def initialize(project_dir:, clock:)
        @path = File.join(project_dir, ".fun-ci", "console.log")
        @clock = clock
      end

      # Appends `text` as one line, stamped with the clock's time in UTC.
      def write(text)
        FileUtils.mkdir_p(File.dirname(@path))
        ignore_file = File.join(File.dirname(@path), ".gitignore")
        File.write(ignore_file, "console.log\n") unless File.exist?(ignore_file)
        File.open(@path, "a") { |file| file.puts("#{@clock.call.utc.iso8601} #{text}") }
      end

      # Past LIMIT bytes, keeps the newest half, from a line start. Written
      # in place: no temporary file to leave in the project, and a renderer
      # that holds the log open goes on appending to the same file.
      def trim
        size = File.size?(@path).to_i
        return if size <= LIMIT

        File.binwrite(@path, File.open(@path) { |file| newest_half(file, size) })
      end

      private

      def newest_half(file, size)
        file.seek(size - (size / 2) - 1)
        file.gets
        file.read
      end
    end
  end
end
