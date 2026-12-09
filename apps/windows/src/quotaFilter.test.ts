/// <reference types="node" />
import assert from "node:assert/strict";
import { test } from "node:test";
import { consistentSamples, currentUsed, type Sample } from "./quotaFilter";

const WEEK = 10_080;
const SESSION = 300;

/** Samples from `[seconds, used]` pairs, oldest first. */
const series = (points: [number, number][]): Sample[] =>
  points.map(([seconds, used]) => ({ t: seconds * 1000, used }));
const used = (samples: Sample[]) => samples.map((sample) => sample.used);

// The cases below are those of Agent Burn's macOS tests (QuotaHistoryTests.swift).

test("an over-count contradicted by a later, lower reading is dropped", () => {
  const samples = series([
    [0, 40],
    [600, 42],
    [1200, 85],
    [1800, 87],
    [2400, 43],
    [3000, 88],
    [3600, 44],
  ]);
  assert.deepEqual(used(consistentSamples(samples, WEEK)), [40, 42, 43, 44]);
});

test("an unconfirmed weekly spike is held back, then accepted after half an hour", () => {
  const spiky = series([
    [0, 50],
    [60, 100],
    [120, 50],
    [180, 100],
  ]);
  assert.deepEqual(used(consistentSamples(spiky, WEEK)), [50, 50]);
  assert.equal(currentUsed(spiky, WEEK), 50);

  // Forty minutes later the reading is still 100: nothing contradicts it any more.
  const confirmed = [...spiky, ...series([[2400, 100]])];
  assert.deepEqual(used(consistentSamples(confirmed, WEEK)), [50, 50, 100, 100]);
  assert.equal(currentUsed(confirmed, WEEK), 100);
});

test("fast growth of a 5-hour session is shown as it is", () => {
  const session = series([
    [0, 10],
    [60, 30],
  ]);
  assert.deepEqual(used(consistentSamples(session, SESSION)), [10, 30]);
  assert.equal(currentUsed(session, SESSION), 30);
});

test("steady growth and a one-point wobble are left alone", () => {
  const steady = series([
    [0, 10],
    [600, 11],
    [1200, 12],
  ]);
  assert.deepEqual(used(consistentSamples(steady, WEEK)), [10, 11, 12]);
  const wobble = series([
    [0, 50],
    [60, 51],
    [120, 50],
  ]);
  assert.deepEqual(used(consistentSamples(wobble, WEEK)), [50, 51, 50]);
});

test("no samples means nothing to show", () => {
  assert.deepEqual(consistentSamples([], WEEK), []);
  assert.equal(currentUsed([], WEEK), undefined);
});

test("a single reading is shown, however high", () => {
  const single = series([[0, 90]]);
  assert.deepEqual(used(consistentSamples(single, WEEK)), [90]);
  assert.equal(currentUsed(single, WEEK), 90);
});

test("a weekly jump that cannot be real is held back, however the clock runs", () => {
  // 10 % to 30 % of a week in twenty minutes: not credible, so not shown until confirmed. The
  // step to 20 % stays within what real use can do (10 points over half as much again).
  const jump = series([
    [0, 10],
    [600, 20],
    [1200, 30],
  ]);
  assert.deepEqual(used(consistentSamples(jump, WEEK)), [10, 20]);
  assert.equal(currentUsed(jump, WEEK), 20);
});

test("real use near 0 is shown, a large jump still held back", () => {
  // 1 % to 7 % within half an hour: heavy use, not an over-count.
  const busy = series([
    [0, 1],
    [600, 7],
  ]);
  assert.deepEqual(used(consistentSamples(busy, WEEK)), [1, 7]);
  assert.equal(currentUsed(busy, WEEK), 7);
  // 1 % to 12 %: past 1.5 × 1 + 10, held back until confirmed.
  const jump = series([
    [0, 1],
    [600, 12],
  ]);
  assert.equal(currentUsed(jump, WEEK), 1);
  // The case the macOS app saw: 99 % served while 49 % was enforced.
  const served = series([
    [0, 49],
    [600, 99],
  ]);
  assert.equal(currentUsed(served, WEEK), 49);
});

test("the stored samples are not modified", () => {
  const samples = series([
    [0, 50],
    [60, 100],
    [120, 50],
  ]);
  const before = JSON.stringify(samples);
  consistentSamples(samples, WEEK);
  currentUsed(samples, WEEK);
  assert.equal(JSON.stringify(samples), before);
});

const HOUR = 3600;

test("a reset inside the cycle keeps the readings before it, the first one after it marked", () => {
  // Claude's weekly limit reset on a Tuesday: its reset day stays Sunday, so the cycle goes on.
  const samples = series([
    [0, 1],
    [20 * HOUR, 41],
    [48 * HOUR, 93],
    [49 * HOUR, 0],
    [50 * HOUR, 2],
    [60 * HOUR, 7],
  ]);
  const kept = consistentSamples(samples, WEEK);
  assert.deepEqual(used(kept), [1, 41, 93, 0, 2, 7]);
  assert.deepEqual(
    kept.map((sample) => sample.reset === true),
    [false, false, false, true, false, false],
  );
  assert.equal(currentUsed(samples, WEEK), 7);
});

test("a reset while the app was closed is found against the last reading before it", () => {
  const samples = series([
    [0, 60],
    [2 * HOUR, 70],
    [14 * HOUR, 5],
    [15 * HOUR, 6],
  ]);
  assert.deepEqual(used(consistentSamples(samples, WEEK)), [60, 70, 5, 6]);
});

test("an over-count that falls back is no reset, even after the app was closed", () => {
  const samples = series([
    [0, 45],
    [11 * HOUR, 99],
    [11 * HOUR + 600, 99],
    [11 * HOUR + 2400, 49],
    [12 * HOUR, 50],
  ]);
  const kept = consistentSamples(samples, WEEK);
  assert.deepEqual(used(kept), [45, 49, 50]);
  assert.ok(kept.every((sample) => !sample.reset));
});

test("one low reading the next one contradicts is no reset", () => {
  const samples = series([
    [0, 90],
    [600, 92],
    [1200, 0],
    [1800, 93],
  ]);
  assert.ok(consistentSamples(samples, WEEK).every((sample) => !sample.reset));
});

test("an over-count read just before the app was closed is no reset when usage resumes lower", () => {
  // The lower readings came over six hours before the fall, but within six hours of the spike.
  const samples = series([
    [0, 45],
    [HOUR, 47],
    [8 * HOUR, 99],
    [8 * HOUR + 600, 99],
    [16 * HOUR, 49],
    [16 * HOUR + 600, 50],
  ]);
  const kept = consistentSamples(samples, WEEK);
  assert.deepEqual(used(kept), [45, 47, 49, 50]);
  assert.ok(kept.every((sample) => !sample.reset));
});

test("a reset is confirmed by a next reading a point above it", () => {
  const samples = series([
    [0, 80],
    [600, 79],
    [1200, 59],
    [1800, 60],
  ]);
  assert.deepEqual(
    consistentSamples(samples, WEEK).map((sample) => sample.reset === true),
    [false, false, true, false],
  );
});

test("a reset while the app was closed long is measured against the level held before closing", () => {
  const samples = series([
    [HOUR, 50],
    [2 * HOUR, 60],
    [3 * HOUR, 70],
    [4 * HOUR, 80],
    [5 * HOUR, 85],
    [6 * HOUR, 85],
    [18 * HOUR, 35],
    [19 * HOUR, 36],
  ]);
  const kept = consistentSamples(samples, WEEK);
  assert.deepEqual(used(kept), [50, 60, 70, 80, 85, 85, 35, 36]);
  assert.equal(kept[6].reset, true);
});

test("a low reading is no reset when the next one is far above it", () => {
  const samples = series([
    [0, 80],
    [600, 79],
    [1200, 42],
    [1800, 60],
    [2400, 61],
  ]);
  assert.ok(consistentSamples(samples, WEEK).every((sample) => !sample.reset));
});
