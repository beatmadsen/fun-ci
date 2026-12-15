# frozen_string_literal: true

# A project directory with the four stage scripts, each passing.
module FunCiTestProject
  def make_project_with_scripts(dir)
    fun_ci_dir = File.join(dir, ".fun-ci")
    Dir.mkdir(fun_ci_dir)
    %w[lint.sh build.sh fast.sh slow.sh].each do |script|
      path = File.join(fun_ci_dir, script)
      File.write(path, "#!/bin/sh\nexit 0\n")
      File.chmod(0o755, path)
    end
  end
end
