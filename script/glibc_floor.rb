# frozen_string_literal: true

require "open3"

# Fails when a Linux renderer asks for a newer glibc than the floor the glibc
# platform gems keep (docs/architecture.md, Distribution), read from the
# versions of the symbols it takes from glibc. The Gems workflow runs it after
# each glibc build.
#
#   ruby script/glibc_floor.rb BINARY FLOOR
module GlibcFloor
  Verdict = Data.define(:passed, :line)
  Need = Data.define(:version, :symbol) do
    def to_s = "#{symbol} (GLIBC_#{version})"
  end

  SYMBOL = /\(?GLIBC_(\d+(?:\.\d+)+)\)?\s+(\S+)\s*$/

  def self.check(dump, floor)
    needs = dump.scan(SYMBOL).map { |version, symbol| Need.new(Gem::Version.new(version), symbol) }
    return Verdict.new(passed: false, line: "names no glibc version: is it a glibc binary?") if needs.empty?

    above = needs.select { |need| need.version > Gem::Version.new(floor) }
    newest = needs.map(&:version).max
    above.empty? ? within(newest, floor) : beyond(newest, floor, above)
  end

  def self.within(newest, floor)
    Verdict.new(passed: true, line: "needs glibc #{newest} at most, within the floor #{floor}")
  end

  def self.beyond(newest, floor, above)
    Verdict.new(passed: false, line: "needs glibc #{newest}, above the floor #{floor}: #{above.join(", ")}")
  end

  def self.dump(binary)
    output, status = Open3.capture2e("objdump", "-T", binary)
    abort "objdump -T #{binary} failed:\n#{output}" unless status.success?

    output
  end

  def self.main(binary, floor)
    verdict = check(dump(binary), floor)
    puts "#{binary} #{verdict.line}"
    exit 1 unless verdict.passed
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: ruby script/glibc_floor.rb BINARY FLOOR" unless ARGV.size == 2
  GlibcFloor.main(*ARGV)
end
