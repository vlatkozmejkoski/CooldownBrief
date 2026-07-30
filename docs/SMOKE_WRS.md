# Windrunner Spire smoke checklist

Use after `npm run generate` and `npm run link:addon`, then `/reload` in Retail.

## Planner

- [ ] `/cdb` opens the planner
- [ ] Windrunner Spire bosses listed: Emberdawn, Derelict Duo, Commander Kroluk, The Restless Heart
- [ ] Timeline rows appear with timestamps for the selected boss
- [ ] Scan Group fills composition from party (or solo player)
- [ ] Click roster slots to cycle class (Shift cycles role)
- [ ] Select a hit, click an available CD short name to assign
- [ ] Unavailable CDs (still on theoretical CD) are disabled
- [ ] Diagnostics reports uncovered hits / conflicts

## Share / bind

- [ ] `/cdb share` prints a `CDB1.` string and sends to party if grouped
- [ ] Second client `/cdb import <string>` creates an imported variant
- [ ] `/cdb lock` binds slots to live players and sets bound plan
- [ ] `/cdb macros` creates `CDB_#` yell macros
- [ ] Ack lines appear after receivers get a shared plan

## Combat / test

- [ ] `/cdb test` starts HUD simulation for selected boss personal CDs
- [ ] HUD shows upcoming personal assignment countdown
- [ ] Options: TTS / sound / party strip / HUD scale
- [ ] On real pull, encounter timeline recognition updates (duration match)
- [ ] `/cdb gather` ON during a pull stores duration events in SavedVariables

## Capture

- [ ] `/cdb scan` prints zone / last encounter IDs
- [ ] Gather buffer length > 0 after a boss with gather enabled
