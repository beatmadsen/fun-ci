# frozen_string_literal: true

module FunCi
  module Leftovers
    # The filesystem as Gone, LegacyPlace and OwnEntries read it, a port tests replace;
    # each call may raise SystemCallError.
    module LocalDisk
      def self.stat(path) = File.stat(path)
      def self.lstat(path) = File.lstat(path)
      def self.empty?(dir) = Dir.empty?(dir)
    end
  end
end
