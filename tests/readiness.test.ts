import { describe, expect, it } from "vitest";

type Assignment = {
  occurrenceId: string;
  token: string;
  slotId: string;
  defTime: number;
  cooldown: number;
};

function simulate(assignments: Assignment[]) {
  const lastReady: Record<string, number> = {};
  const results: Array<{ occurrenceId: string; token: string; ready: boolean }> = [];
  const sorted = [...assignments].sort((a, b) => a.defTime - b.defTime);
  for (const assignment of sorted) {
    const key = `${assignment.slotId}:${assignment.token}`;
    const readyAt = lastReady[key] ?? 0;
    const ready = assignment.defTime >= readyAt;
    results.push({ occurrenceId: assignment.occurrenceId, token: assignment.token, ready });
    if (ready) {
      lastReady[key] = assignment.defTime + assignment.cooldown;
    }
  }
  return results;
}

describe("readiness simulation", () => {
  it("flags overlapping uses of the same token", () => {
    const results = simulate([
      { occurrenceId: "a", token: "amz", slotId: "slot1", defTime: 10, cooldown: 180 },
      { occurrenceId: "b", token: "amz", slotId: "slot1", defTime: 60, cooldown: 180 },
      { occurrenceId: "c", token: "amz", slotId: "slot1", defTime: 200, cooldown: 180 },
    ]);
    expect(results.map((r) => r.ready)).toEqual([true, false, true]);
  });
});
