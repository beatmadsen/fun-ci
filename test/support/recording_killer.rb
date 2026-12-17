# frozen_string_literal: true

# Stands in for Process.kill where code stops processes: records each signal
# it is asked to send, by name, in order, and answers a probe (signal 0) as
# for a target that is gone, unless the test names the target among
# `living`, which answers one probe as alive. A target in `answers` raises
# its error for every signal, after recording it, and for a probe. A target
# in `on` has its callable run as it is signalled, before the signal is
# recorded. Probes are not recorded.
class RecordingKiller
  attr_reader :sent

  # answers: { target => error class }; living: targets alive at their first
  # probe; on: { target => callable }.
  def initialize(answers: {}, living: [], on: {})
    @answers = answers
    @living = living.dup
    @on = on
    @sent = []
  end

  def call(signal, target)
    return probe(target) if signal.is_a?(Integer)

    @on[target]&.call
    @sent << [signal, target]
    raise @answers[target] if @answers.key?(target)
  end

  private

  def probe(target)
    raise @answers.fetch(target, Errno::ESRCH) unless @living.include?(target)

    @living.delete_at(@living.index(target))
  end
end
