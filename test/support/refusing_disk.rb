# frozen_string_literal: true

require "fun_ci/leftovers/gone"

# The local disk as Leftovers::Gone reads it, except that stat and lstat of
# `folder` and anything under it fail with EACCES, as they do while a folder
# above shuts out fun-ci's user. Tests run as root in CI's containers, where
# no mode shuts anyone out.
RefusingDisk = Data.define(:folder)

# Reopened rather than in Data.define's block, which mutineer would attribute to the test.
class RefusingDisk
  def stat(path) = refusing(path) { File.stat(path) }
  def lstat(path) = refusing(path) { File.lstat(path) }
  def empty?(dir) = refusing(dir) { Dir.empty?(dir) }

  private

  def refusing(path)
    raise Errno::EACCES, path if path == folder || path.start_with?("#{folder}/")

    yield
  end
end
