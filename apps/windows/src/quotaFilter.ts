/**
 * Quota readings can be wrong: a provider sometimes serves a higher usage than it enforces
 * (Agent Burn's macOS app saw Codex report 99 % while enforcing 49 %). The rules here come from
 * its `QuotaHistory.swift` and are applied when a series is read, never when it is saved, so
 * the stored readings stay as they were measured.
 */

export interface Sample {
  t: number;
  used: number;
  /** Set when a series is read, never stored: the first reading after a reset inside its cycle. */
  reset?: true;
}

/** Readings this close to the newest one confirm or contradict it. */
const RECENT_MS = 30 * 60_000;
/** Only a weekly window is too slow to roughly double within half an hour. */
const WEEKLY_MINUTES = 2 * 24 * 60;

/**
 * Weekly usage cannot jump far above the lowest recent reading: it is an unconfirmed over-count.
 * The macOS app allows 3 points over half as much again; near 0 that held back real use (1 to 7 %
 * in half an hour), so 10 points are allowed here. 49 to 99 % is still held back.
 */
const isOverCount = (used: number, floor: number, windowMinutes: number): boolean =>
  windowMinutes >= WEEKLY_MINUTES && used > floor * 1.5 + 10;

/** The samples of the newest reading's last half hour, newest first. */
function recentSamples(samples: Sample[]): Sample[] {
  const newest = samples[samples.length - 1];
  const recent: Sample[] = [];
  for (let index = samples.length - 1; index >= 0; index--) {
    if (newest.t - samples[index].t > RECENT_MS) break;
    recent.push(samples[index]);
  }
  return recent;
}

/** A reset inside a cycle (Claude's weekly limit can be reset before its fixed day) drops this far. */
const RESET_DROP = 20;
/** The readings a reset must fall below: those of the hours before the last reading, or of its
 * last half hour after the app was closed this long. */
const RESET_LOOKBACK_MS = 6 * 60 * 60_000;

/**
 * Where the usage was reset inside the cycle: the index of each part's first reading. A reset is a
 * reading at least `RESET_DROP` points below every reading of the hours up to the one before it
 * (and the last one before those), which the next reading confirms, a point higher at most. The
 * hours are counted back from the reading before, not from the drop. After the app was closed for
 * longer, only its last half hour counts: a level held that long was real, as a jump is accepted
 * after it (see `currentUsed`), while an over-count read just before closing is still measured
 * against the lower readings that preceded it.
 */
function resetStarts(samples: Sample[]): number[] {
  const starts = [0];
  for (let index = 1; index < samples.length; index++) {
    const from = starts[starts.length - 1];
    const last = samples[index - 1].t;
    const lookback = samples[index].t - last > RESET_LOOKBACK_MS ? RECENT_MS : RESET_LOOKBACK_MS;
    let lowest = Infinity;
    for (let before = index - 1; before >= from; before--) {
      lowest = Math.min(lowest, samples[before].used);
      if (last - samples[before].t > lookback) break;
    }
    const drop = samples[index].used;
    const threshold = lowest - RESET_DROP;
    const next = samples[index + 1];
    // The point of margin is for two sources a point apart, not for a reading far above the drop.
    const confirmed = !next || next.used <= threshold || next.used <= Math.min(threshold, drop) + 1;
    if (drop <= threshold && confirmed) starts.push(index);
  }
  return starts;
}

/**
 * The samples of one cycle without the provider's over-counts, oldest first, each part after a
 * reset inside the cycle filtered on its own, its first reading marked `reset`.
 */
export function consistentSamples(samples: Sample[], windowMinutes: number): Sample[] {
  const starts = resetStarts(samples);
  return starts.flatMap((start, part) => {
    const kept = consistentPart(samples.slice(start, starts[part + 1] ?? samples.length), windowMinutes);
    return part > 0 && kept.length > 0 ? [{ ...kept[0], reset: true as const }, ...kept.slice(1)] : kept;
  });
}

/**
 * The samples of one part of a cycle without the provider's over-counts, oldest first.
 *
 * Usage never falls between two resets, so a sample above a later, lower one was an over-count.
 * A jump at the very end that no later reading confirms yet is held back the same way, until
 * half an hour passes without a lower reading.
 */
function consistentPart(samples: Sample[], windowMinutes: number): Sample[] {
  const kept: Sample[] = [];
  let lowestLater = Infinity;
  for (let index = samples.length - 1; index >= 0; index--) {
    const sample = samples[index];
    if (sample.used > lowestLater + 1) continue;
    lowestLater = Math.min(lowestLater, sample.used);
    kept.push(sample);
  }
  kept.reverse();
  if (kept.length === 0) return kept;
  const floor = Math.min(...recentSamples(kept).map((sample) => sample.used));
  while (kept.length > 0 && isOverCount(kept[kept.length - 1].used, floor, windowMinutes)) {
    kept.pop();
  }
  return kept;
}

/**
 * The usage to show now, given the cycle's samples with the newest reading last. It is the
 * newest recent reading that is not an unconfirmed over-count, or the newest one if all are.
 */
export function currentUsed(samples: Sample[], windowMinutes: number): number | undefined {
  if (samples.length === 0) return undefined;
  const recent = recentSamples(samples);
  const floor = Math.min(...recent.map((sample) => sample.used));
  return (recent.find((sample) => !isOverCount(sample.used, floor, windowMinutes)) ?? recent[0]).used;
}
