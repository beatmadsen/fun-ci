# frozen_string_literal: true

require_relative "hook_script"

module FunCi
  module Setup
    # fun-ci 1.x ran the background pipeline from a pre-commit hook, before
    # the commit existed. The hook fun-ci wrote goes on upgrade, and is warned
    # about until then; one someone wrote by hand that still calls fun-ci is
    # warned about, never touched.
    class LegacyHooks
      WARNING = ".git/hooks/pre-commit calls fun-ci, which now runs after the commit: " \
                "take fun-ci out of it and run `fun-ci install-hooks`"
      NOT_UPGRADED = "fun-ci 1.x's pre-commit hook is still installed, so each run tests the commit before yours " \
                     "and yours gets none: run `fun-ci install-hooks`"
      # fun-ci run as a command, by its name or a path to it; not a path into .fun-ci/, where projects keep their
      # stage scripts, nor one into a folder named fun-ci.
      CALLS_FUN_CI = %r{(?<![\w.-])fun-ci(?![\w./-])}

      def initialize(project_root)
        @hook = File.join(project_root, ".git", "hooks", "pre-commit")
      end

      def remove(stdout)
        return unless File.exist?(@hook) && HookScript.managed?(File.read(@hook))

        File.delete(@hook)
        stdout.puts "Removed fun-ci's 1.x pre-commit hook; the background pipeline now runs from post-commit."
      end

      def warnings
        return [] unless File.exist?(@hook)

        script = File.read(@hook)
        return [NOT_UPGRADED] if HookScript.managed?(script)

        script.match?(CALLS_FUN_CI) ? [WARNING] : []
      end
    end
  end
end
