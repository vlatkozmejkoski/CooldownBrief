# CooldownBrief content

Author season data in [`default.json`](default.json).

```sh
npm run generate
```

Never hand-edit `addon/CooldownBrief/Generated/Data.lua`.

## Schema

- `dungeons[]` — current-season M+ pool (v1: Windrunner Spire only)
- `backgroundFileID` — Blizzard loading-screen / journal art FileDataID used as planner wallpaper
  (preferred over shipping TGA). Optional fallback: `Media/Background/bg-<ABBR>.tga`
- `cooldowns[]` — composition-aware assignable catalog (`healer` / `raid` / `external` / `personal`)
- Boss timelines use `phases` (preferred) and optional `abilities` duration hints for combat matching

## Wallpaper sources

Use official client art via FileDataID (from Map → LoadingScreen → `MainImageFileDataID` on
[wago.tools](https://wago.tools)):

| Dungeon | Map ID | LoadingScreenID | backgroundFileID |
|---|---|---|---|
| Windrunner Spire | 2805 | 653 | 7266211 |

## Capture workflow

1. `/cdb gather` in game before a pull
2. Kill the boss
3. Inspect `CooldownBriefDB.capture.gathers` in SavedVariables
4. Update `durations` / `durationGroups` in JSON and regenerate
