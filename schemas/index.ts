import { z } from "zod";

export const DefMarkerSchema = z.object({
  mode: z.enum([
    "BEFORE_CAST_START",
    "AFTER_CAST_START",
    "BEFORE_CAST_END",
    "AFTER_CAST_END",
  ]),
  offset: z.number().int().default(0),
});

export const AbilityEventSchema = z.object({
  spellID: z.number().int().positive(),
  name: z.string().min(1),
  at: z.number().nonnegative().optional(),
  firstAt: z.number().nonnegative().optional(),
  period: z.number().optional(),
  cast: z.number().nonnegative().optional(),
  aoe: z.boolean().optional(),
  customName: z.string().optional(),
  allowedInPlan: z.boolean().optional(),
  allowInTimeline: z.boolean().optional(),
  durations: z.array(z.number().nonnegative()).optional(),
  defMarker: DefMarkerSchema.optional(),
});

export const PhaseSchema = z.object({
  name: z.string().optional(),
  firstAt: z.number().nonnegative(),
  period: z.number().nonnegative().optional(),
  count: z.number().int().positive().optional(),
  events: z.array(AbilityEventSchema).min(1),
});

export const DurationGroupSchema = z.union([
  z.array(z.number().int().positive()),
  z.object({
    kind: z.literal("threshold"),
    first: z.number().int().positive(),
    rest: z.number().int().positive(),
  }),
]);

export const BossSchema = z.object({
  id: z.number().int().positive(),
  name: z.string().min(1),
  enable: z.boolean().optional(),
  phases: z.array(PhaseSchema).optional(),
  abilities: z.array(AbilityEventSchema).optional(),
  durationGroups: z.record(z.string(), DurationGroupSchema).optional(),
});

export const DungeonSchema = z.object({
  id: z.string().min(1),
  name: z.string().min(1),
  abbr: z.string().min(1),
  /** Short nav label like MDT (SPIRE, SEAT). Defaults to abbr. */
  navLabel: z.string().min(1).optional(),
  icon: z.number().int().optional(),
  iconSpellID: z.number().int().optional(),
  /** Official loading-screen / journal art FileDataID for planner wallpaper. */
  backgroundFileID: z.number().int().positive().optional(),
  zoneID: z.number().int().nonnegative(),
  trash: z
    .array(
      z.object({
        spellID: z.number().int().positive(),
        name: z.string().min(1),
      }),
    )
    .default([]),
  bosses: z.array(BossSchema).min(1),
});

export const CooldownSchema = z.object({
  token: z.string().min(1),
  spellID: z.number().int().positive(),
  name: z.string().min(1),
  short: z.string().min(1),
  cooldown: z.number().nonnegative(),
  class: z.string().min(1).optional(),
  role: z.enum(["TANK", "HEALER", "DAMAGER"]).optional(),
  spec: z.string().optional(),
  category: z.enum(["healer", "raid", "external", "personal"]),
  charges: z.number().int().positive().optional(),
});

export const DataFileSchema = z.object({
  schemaVersion: z.literal(1),
  season: z.string().min(1),
  fightLength: z.number().positive().default(300),
  dungeons: z.array(DungeonSchema).min(1),
  cooldowns: z.array(CooldownSchema).min(1),
});

export type DataFile = z.infer<typeof DataFileSchema>;
export type Cooldown = z.infer<typeof CooldownSchema>;
export type Dungeon = z.infer<typeof DungeonSchema>;
