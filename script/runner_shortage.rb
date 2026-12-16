# frozen_string_literal: true

require "json"

# Whether a workflow run is run again because GitHub found no runner for some
# of its jobs. A job no hosted runner takes within 15 minutes is cancelled with
# no step run, and its run reads as failed; that happened to the macOS arm64
# job of 6 of 25 first attempts of the Gems workflow (15 and 16 December 2026).
# A run with a job that failed on its own, or that somebody cancelled, stays as
# it ended. .github/workflows/rerun-starved.yml asks after each failed Gems run.
#
#   ruby script/runner_shortage.rb RUN_ID >> "$GITHUB_OUTPUT"
module RunnerShortage
  NO_RUNNER = "was not acquired by Runner"
  SETTLED = %w[success skipped].freeze
  ATTEMPTS = 3

  # jobs: the run's latest attempt as GitHub lists its jobs, each with the "annotations" GitHub put on it.
  def self.rerun?(attempt, jobs)
    short = jobs.reject { |job| SETTLED.include?(job["conclusion"]) }
    attempt < ATTEMPTS && short.any? && short.all? { |job| starved?(job) }
  end

  def self.starved?(job) = job["annotations"].any? { |note| note["message"].include?(NO_RUNNER) }

  def self.output(rerun) = "rerun=#{rerun}\n"

  def self.attempt(run) = gh("repos/{owner}/{repo}/actions/runs/#{run}").fetch("run_attempt")

  def self.jobs(run)
    listed = gh("repos/{owner}/{repo}/actions/runs/#{run}/jobs?per_page=100").fetch("jobs")
    listed.map { |job| job.merge("annotations" => gh("repos/{owner}/{repo}/check-runs/#{job["id"]}/annotations")) }
  end

  def self.gh(path) = JSON.parse(IO.popen(["gh", "api", path], &:read))
end

if $PROGRAM_NAME == __FILE__
  run = Integer(ARGV.fetch(0))
  print RunnerShortage.output(RunnerShortage.rerun?(RunnerShortage.attempt(run), RunnerShortage.jobs(run)))
end
