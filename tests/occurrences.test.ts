/** Pure occurrence timing helpers mirrored for unit tests. */

type Event = {
  spellID: number;
  name: string;
  at?: number;
  cast?: number;
  allowedInPlan?: boolean;
};

type Phase = {
  name?: string;
  firstAt: number;
  period?: number;
  count?: number;
  events: Event[];
};

export function generateFromPhases(
  bossId: number,
  bossName: string,
  phases: Phase[],
  fightLength = 300,
) {
  const list: Array<{ id: string; time: number; spellID: number }> = [];
  const counters: Record<number, number> = {};
  for (const phase of phases) {
    const period = phase.period ?? 0;
    let cycle = 0;
    let phaseStart = phase.firstAt;
    while (phaseStart <= fightLength) {
      cycle += 1;
      if (phase.count && cycle > phase.count) break;
      for (const event of phase.events) {
        if (event.allowedInPlan === false) continue;
        const time = phaseStart + (event.at ?? 0);
        if (time > fightLength) continue;
        counters[event.spellID] = (counters[event.spellID] ?? 0) + 1;
        list.push({
          id: `${bossId}:${event.spellID}:${counters[event.spellID]}`,
          time,
          spellID: event.spellID,
        });
      }
      if (!period || period <= 0) break;
      phaseStart += period;
    }
  }
  return list.sort((a, b) => a.time - b.time || a.id.localeCompare(b.id));
}

describe("occurrence generator", () => {
  it("expands Emberdawn-like rotation", () => {
    const list = generateFromPhases(3056, "Emberdawn", [
      {
        name: "Setup",
        firstAt: 6,
        period: 0,
        events: [{ spellID: 466556, name: "Flaming Updraft", at: 0 }],
      },
      {
        name: "Rotation",
        firstAt: 15,
        period: 56,
        events: [
          { spellID: 465904, name: "Burning Gale", at: 0 },
          { spellID: 466556, name: "Flaming Updraft", at: 30 },
          { spellID: 466556, name: "Flaming Updraft", at: 46 },
        ],
      },
    ], 120);
    expect(list[0]?.time).toBe(6);
    expect(list.some((item) => item.time === 15 && item.spellID === 465904)).toBe(true);
    expect(list.some((item) => item.time === 71 && item.spellID === 465904)).toBe(true);
  });
});
