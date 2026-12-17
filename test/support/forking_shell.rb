# frozen_string_literal: true

# A shell script that forks for as long as it lives, so a group kill
# reaches it mid-fork. On macOS one kill(KILL, -group) misses the child born
# in a fork the signal caught in progress, and nothing else ends that child:
# one KILL left a member alive in 30 of 40 groups forking as this one does
# on macOS, and in none of 40 on Linux.
module ForkingShell
  # Forks in bursts, each killed and reaped before the next, so the shell is
  # forking most of the time and never holds more than twenty children. It
  # runs `announce`, a shell command, ten forks into its first burst, so a
  # kill that follows what it says reaches it while it forks.
  def self.bursts(announce)
    "n=0; while :; do for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do sleep 300 & " \
      "n=$((n + 1)); [ $n = 10 ] && #{announce}; done; kill $(jobs -p) 2>/dev/null; wait; done"
  end
end
