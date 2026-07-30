# CooldownBrief

Standalone World of Warcraft Mythic+ addon for planning party-wide boss cooldown
coverage on a timeline. One planner assigns healer majors, raid CDs, and
externals to boss hits; the party binds abstract class/spec slots to real
players; combat shows personal reminders plus optional party coverage.

Slash commands: `/cdb` or `/cooldownbrief`.

The MVP targets Retail `12.0.7` (`Interface: 120007`) with a vertical slice of
**Windrunner Spire** only.

## Install

**Development (recommended):** link the repo into WoW so edits apply after
`/reload`.

```sh
npm install
npm run generate
npm run link:addon
# or:
pwsh tools/link-addon.ps1 -AddOnsPath "C:\Games\World of Warcraft\_retail_\Interface\AddOns"
```

Then edit files under `addon/CooldownBrief` and run `/reload` in game.

**Manual install:** copy `addon/CooldownBrief` to
`_retail_/Interface/AddOns/CooldownBrief`, confirm `CooldownBrief.toc` is
directly inside that folder, then restart or `/reload` WoW.

## Use

1. `/cdb` — open the planner
2. Set a 5-man composition (live scan or mock roster)
3. Assign cooldowns to planable boss hits on Windrunner Spire
4. Review diagnostics (uncovered hits, CD conflicts)
5. `/cdb share` or export a `CDB1.` string; bind slots to party members
6. During the boss (or `/cdb test`), see personal upcoming CDs

Other commands: `/cdb help`, `/cdb status`, `/cdb import`, `/cdb lock`,
`/cdb scan`, `/cdb gather`, `/cdb macros`, `/cdb hud`, `/cdb options`.

## Develop

```sh
npm install
npm run generate
npm run check
```

Author content in `data/default.json`. Never hand-edit
`addon/CooldownBrief/Generated/Data.lua`.

## Smoke checklist (Windrunner Spire)

See [docs/SMOKE_WRS.md](docs/SMOKE_WRS.md).
