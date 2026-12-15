# frozen_string_literal: true

require "fileutils"
require "find"

module FunCi
  module Pipeline
    # A folder of fun-ci's and everything in it, which fun-ci removes even
    # where a tool left part of it read-only, as Go leaves its module cache.
    # It gives the owner the run of the folders inside it, and changes nothing
    # outside it, a link's target included.
    class FolderTree
      def initialize(path)
        @path = path
      end

      # Each folder in it, itself too, readable, writable and searchable by
      # its owner, so each entry can go; a link is left as it is.
      def open_up
        return unless there?

        Find.find(@path) { |entry| open_folder(entry) }
      end

      # Removes what it holds but the entry named +kept+, a link as a link,
      # once its folders are open.
      def remove_all_but(kept)
        return unless there?

        Dir.children(@path).reject { |name| name == kept }.each { |name| FileUtils.rm_r(File.join(@path, name)) }
      end

      # Removes it, its read-only folders too. Raises SystemCallError when
      # it can't.
      def remove
        open_up
        FileUtils.rm_r(@path) if there?
      end

      def there?
        File.lstat(@path)
        true
      rescue Errno::ENOENT
        false
      end

      private

      def open_folder(entry)
        stat = File.lstat(entry)
        File.chmod(stat.mode | 0o700, entry) if stat.directory?
      end
    end
  end
end
