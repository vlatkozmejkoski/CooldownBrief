local _, CDB = ...

local occurrences = CDB:RegisterModule("Planner.Occurrences", {})

local function defTime(at, cast, marker)
  cast = cast or 0
  marker = marker or { mode = "AFTER_CAST_END", offset = 0 }
  local offset = (marker.offset or 0) / 1000
  local mode = marker.mode or "AFTER_CAST_END"
  if mode == "BEFORE_CAST_START" then
    return at + offset
  elseif mode == "AFTER_CAST_START" then
    return at + offset
  elseif mode == "BEFORE_CAST_END" then
    return at + cast + offset
  end
  return at + cast + offset
end

local function pushOccurrence(list, boss, event, time, index, phaseName, phaseIndex)
  list[#list + 1] = {
    id = string.format("%d:%d:%d", boss.id, event.spellID, index),
    bossId = boss.id,
    bossName = boss.name,
    spellID = event.spellID,
    name = event.name,
    customName = event.customName,
    label = event.customName or event.name,
    time = time,
    cast = event.cast or 0,
    aoe = event.aoe,
    allowedInPlan = event.allowedInPlan ~= false,
    allowInTimeline = event.allowInTimeline ~= false,
    defTime = defTime(time, event.cast, event.defMarker),
    phaseName = phaseName,
    phaseIndex = phaseIndex,
    occurrenceIndex = index,
  }
end

function occurrences:GenerateFromAbilities(boss, fightLength)
  local list = {}
  fightLength = fightLength or (CDB.Data and CDB.Data.fightLength) or 300
  local counters = {}
  for _, ability in ipairs(boss.abilities or {}) do
    if ability.firstAt ~= nil and ability.allowedInPlan ~= false then
      local period = ability.period or 0
      local time = ability.firstAt
      local index = 0
      while time <= fightLength do
        index = index + 1
        counters[ability.spellID] = (counters[ability.spellID] or 0) + 1
        pushOccurrence(list, boss, ability, time, counters[ability.spellID], nil, nil)
        if not period or period <= 0 then
          break
        end
        time = time + period
      end
    end
  end
  return list
end

function occurrences:GenerateFromPhases(boss, fightLength)
  local list = {}
  fightLength = fightLength or (CDB.Data and CDB.Data.fightLength) or 300
  local counters = {}
  for phaseIndex, phase in ipairs(boss.phases or {}) do
    local period = phase.period or 0
    local maxCount = phase.count
    local cycle = 0
    local phaseStart = phase.firstAt
    while phaseStart <= fightLength do
      cycle = cycle + 1
      if maxCount and cycle > maxCount then
        break
      end
      for _, event in ipairs(phase.events or {}) do
        if event.allowedInPlan ~= false then
          local time = phaseStart + (event.at or 0)
          if time <= fightLength then
            counters[event.spellID] = (counters[event.spellID] or 0) + 1
            pushOccurrence(
              list,
              boss,
              event,
              time,
              counters[event.spellID],
              phase.name,
              phaseIndex
            )
          end
        end
      end
      if not period or period <= 0 then
        break
      end
      phaseStart = phaseStart + period
    end
  end
  return list
end

function occurrences:GenerateForBoss(boss, fightLength)
  if not boss then
    return {}
  end
  local list
  if boss.phases and #boss.phases > 0 then
    list = self:GenerateFromPhases(boss, fightLength)
  else
    list = self:GenerateFromAbilities(boss, fightLength)
  end
  table.sort(list, function(a, b)
    if a.time == b.time then
      return a.id < b.id
    end
    return a.time < b.time
  end)
  return list
end

function occurrences:GenerateForDungeon(dungeon, fightLength)
  local byBoss = {}
  if not dungeon then
    return byBoss
  end
  for _, boss in ipairs(dungeon.bosses or {}) do
    if boss.enable ~= false then
      byBoss[boss.id] = self:GenerateForBoss(boss, fightLength)
    end
  end
  return byBoss
end

function occurrences:ListDungeons()
  local data = CDB.Data
  return (data and data.dungeons) or {}
end

function occurrences:GetDungeon(dungeonId)
  local data = CDB.Data
  if not data then
    return nil
  end
  for _, dungeon in ipairs(data.dungeons or {}) do
    if dungeon.id == dungeonId then
      return dungeon
    end
  end
  return data.dungeons and data.dungeons[1]
end

function occurrences:NavLabel(dungeon)
  if not dungeon then
    return "?"
  end
  return dungeon.navLabel or dungeon.abbr or dungeon.id or "?"
end

function occurrences:GetBoss(dungeonId, bossId)
  local dungeon = self:GetDungeon(dungeonId)
  if not dungeon then
    return nil
  end
  for _, boss in ipairs(dungeon.bosses or {}) do
    if boss.id == bossId then
      return boss, dungeon
    end
  end
  return nil, dungeon
end
