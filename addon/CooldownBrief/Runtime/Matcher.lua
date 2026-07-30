local _, CDB = ...

local matcher = CDB:RegisterModule("Runtime.Matcher", {})

function matcher:RoundDuration(duration)
  local value = CDB:GetModule("Util").ReadableNumber(duration)
  if not value then
    return nil
  end
  return CDB:GetModule("Util").Round(value, 1)
end

function matcher:Reset(boss)
  self.boss = boss
  self.counts = {}
  self.byDuration = {}
  if not boss then
    return
  end
  for _, ability in ipairs(boss.abilities or {}) do
    for _, duration in ipairs(ability.durations or {}) do
      local rounded = self:RoundDuration(duration)
      if rounded then
        local key = tostring(rounded)
        self.byDuration[key] = self.byDuration[key] or {}
        local list = self.byDuration[key]
        list[#list + 1] = ability.spellID
      end
    end
  end
end

function matcher:ResolveSpellID(duration)
  local rounded = self:RoundDuration(duration)
  if not rounded then
    return nil
  end
  local key = tostring(rounded)
  local boss = self.boss
  if boss and boss.durationGroups and boss.durationGroups[key] then
    local rule = boss.durationGroups[key]
    self.counts[key] = (self.counts[key] or 0) + 1
    local count = self.counts[key]
    if type(rule) == "table" and rule.kind == "threshold" then
      return count == 1 and rule.first or rule.rest
    end
    if type(rule) == "table" then
      local index = ((count - 1) % #rule) + 1
      return rule[index]
    end
  end

  local list = self.byDuration[key]
  if not list or #list == 0 then
    return nil
  end
  if #list == 1 then
    return list[1]
  end
  self.counts[key] = (self.counts[key] or 0) + 1
  local index = ((self.counts[key] - 1) % #list) + 1
  return list[index]
end

function matcher:MatchEvent(eventInfo)
  if not eventInfo then
    return nil, nil
  end
  local util = CDB:GetModule("Util")
  -- Timeline spellID/duration are often Secret during encounters; never compare them raw.
  local spellID = util.ReadableNumber(eventInfo.spellID or eventInfo.SpellID)
  local duration = util.ReadableNumber(eventInfo.duration or eventInfo.Duration)
  if (not spellID or spellID == 0) and duration then
    spellID = self:ResolveSpellID(duration)
  end
  return spellID, duration
end
