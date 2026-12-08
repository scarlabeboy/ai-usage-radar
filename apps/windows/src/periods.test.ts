/// <reference types="node" />
import assert from "node:assert/strict";
import { test } from "node:test";
import { shownDates } from "./periods";

const day = (date: string, tokens: number) => ({ date, tokens, cost: tokens / 1000 });

test("the whole history starts on its first day with usage and ends today", () => {
  const daily = [day("2026-12-01", 5), day("2026-11-27", 3), day("2026-11-20", 0)];
  assert.deepEqual(shownDates(null, daily, "2026-12-08"), { since: "2026-11-27", until: "2026-12-08" });
});

test("a period keeps its own dates, even before its first usage", () => {
  assert.deepEqual(shownDates({ since: "2026-12-01" }, [day("2026-12-05", 5)], "2026-12-08"), {
    since: "2026-12-01",
    until: "2026-12-08",
  });
  assert.deepEqual(shownDates({ since: "2026-12-07", until: "2026-12-07" }, [], "2026-12-08"), {
    since: "2026-12-07",
    until: "2026-12-07",
  });
});

test("the whole history without any usage has no dates", () => {
  assert.equal(shownDates(null, [day("2026-12-01", 0)], "2026-12-08"), null);
});
