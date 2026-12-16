#!/usr/bin/env bash
# Measures the effect of a utility QoS clamp on a process test held to
# ProcessDeadline's 5 s: runs a process test file (FILE, by default
# test/integration/process/test_process_runner_over_budget.rb) RUNS times
# under MUTATION_TESTING at utility (taskpolicy -c utility) and at
# normal priority, each beside HOGS normal-priority busy loops (`yes`), and
# prints each priority's slowest test and how many of its runs failed. macOS
# only. Start it at normal priority and nice 0: not from a clamped parent, nor
# as a zsh background job, which zsh nices by 5.
# Usage: script/starved_deadline.sh [HOGS] [RUNS] [FILE]   (default: 14 20; 28 takes every core for minutes)
set -uo pipefail
[[ "$(uname)" == Darwin ]] || { echo "starved_deadline: macOS only (taskpolicy)" >&2; exit 2; }
hogs_wanted=${1:-14}
runs=${2:-20}
file=${3:-test/integration/process/test_process_runner_over_budget.rb}
root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
hogs=()
stop_hogs() {
  if ((${#hogs[@]})); then
    kill "${hogs[@]}" 2>/dev/null
    wait "${hogs[@]}" 2>/dev/null
  fi
  hogs=()
}
trap 'stop_hogs; rm -rf "$work"' EXIT
cd "$root"
measure() { # name, then the command prefix that sets its priority
  local name=$1
  shift
  for ((i = 0; i < hogs_wanted; i++)); do yes > /dev/null & hogs+=($!); done
  for ((i = 1; i <= runs; i++)); do
    MUTATION_TESTING=1 "$@" bundle exec ruby -Itest -Ilib "$file" -v >> "$work/$name" 2>&1
  done
  stop_hogs
  ruby -e 'out = File.read(ARGV[0])
    slowest = out.scan(/ = ([\d.]+) s = /).flatten.map(&:to_f).max.to_f
    failed = out.scan(/^\d+ runs, \d+ assertions, (\d+) failures, (\d+) errors/).count { |f, e| f != "0" || e != "0" }
    printf("%-8s slowest test %.2f s, %d of %s runs failed\n", ARGV[1], slowest, failed, ARGV[2])
    puts out.scan(/still waiting on a process.*/).uniq' "$work/$name" "$name" "$runs"
}
echo "$file beside $hogs_wanted normal-priority hogs, $runs runs each, started at nice $(ps -o nice= -p $$ | tr -d ' ')"
measure utility taskpolicy -c utility
measure normal env
