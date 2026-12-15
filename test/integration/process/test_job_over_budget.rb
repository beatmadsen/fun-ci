# frozen_string_literal: true

require_relative "../../test_helper"
require_relative "../../support/job_run_kit"
require_relative "../../support/body_script"
require_relative "../../support/process_deadline"
require_relative "../../support/fifo"
require_relative "../../support/lifeline"

# A job past its budget is killed with its process group, its script run by
# the real process runner within the job's own budget (acceptance-tests.md,
# AT-13.9). That it is recorded out of time is decided in memory
# (test_job_run.rb). The job runs at the test's own priority: at a job's own
# the machine's other work starves its script (test_job_priority.rb pins it).
class TestJobOverBudget < Minitest::Test
  include JobRunKit
  include ProcessDeadline

  # The budget runs out when the child says it has started, having taken
  # hold of the lifeline: on a clock, a script that started late was killed
  # before it had started the child, and nothing was shown to die.
  def test_should_kill_the_process_a_job_past_its_budget_started
    Lifeline.open(@dir) do |lifeline|
      overrun(lifeline)

      assert(within_deadline { lifeline.all_ended? })
    end
  end

  def test_should_hold_the_script_to_the_job_s_own_budget
    asked = []
    write_job("true")
    start_job(time_budgets: { "jobs/mutation" => 17 },
              budget_timer: ->(reading, budget) { (asked << budget) && reading.join })

    assert_equal [17], asked
  end

  private

  # A job whose script starts a child in its group, which takes hold of the
  # lifeline, says it has started and outlives any deadline unless killed.
  def overrun(lifeline)
    Fifo.open(File.join(@dir, "started")) do |started|
      write_job("(#{lifeline.hold}; echo > '#{started.path}'; exec sleep 300) &\nwait")
      start_job(budget_timer: ->(*) { started.line && nil })
    end
  end

  def write_job(body)
    script = File.join(project, ".fun-ci", "daily", "mutation.sh")
    File.delete(script)
    BodyScript.write(script, body)
  end

  def start_job(**given)
    seams = FunCi::Pipeline::Seams.new(stage_dir: -> { FakeStageDir.new },
                                       priorities: FunCi::Pipeline::Priorities::NONE, **given)
    commit = FunCi::Pipeline::Commit.new(sha: SHA, branch: "main")
    within_deadline { FunCi::Jobs::JobRun.new(job, commit, site, seams).start }
  end
end
