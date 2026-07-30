local _, CDB = ...

local capture = CDB:RegisterModule("Capture", {})
capture.gathering = false
capture.buffer = {}

function capture:Initialize()
  local bus = CDB:GetModule("EventBus")
  bus:On("ENCOUNTER_START", function(encounterID, encounterName, difficultyID, groupSize)
    local db = CDB:GetModule("Database")
    local name, instanceType, difficultyIndex, difficultyName, _, _, _, instanceID = GetInstanceInfo()
    db.data.capture.lastScan = {
      encounterID = encounterID,
      encounterName = encounterName,
      difficultyID = difficultyID,
      groupSize = groupSize,
      zoneName = name,
      zoneID = instanceID,
      at = time and time() or 0,
    }
    CDB:Print(string.format(
      "Scan: encounter %s (%s) zoneID=%s",
      tostring(encounterName),
      tostring(encounterID),
      tostring(instanceID)
    ))
    if self.gathering then
      self.buffer = {
        encounterID = encounterID,
        encounterName = encounterName,
        events = {},
        startedAt = GetTime and GetTime() or 0,
      }
    end
  end, self)
  bus:RegisterGameEvent("ENCOUNTER_START")

  bus:On("ENCOUNTER_TIMELINE_EVENT_ADDED", function(eventInfo)
    if not self.gathering or not self.buffer then
      return
    end
    local util = CDB:GetModule("Util")
    local duration = util.ReadableNumber(eventInfo and (eventInfo.duration or eventInfo.Duration))
    local spellID = util.ReadableNumber(eventInfo and (eventInfo.spellID or eventInfo.SpellID))
    -- Skip secret payloads — storing/tostring on secrets errors under Midnight.
    if not duration and not spellID then
      self.buffer.secretSkipped = (self.buffer.secretSkipped or 0) + 1
      return
    end
    local now = GetTime and GetTime() or 0
    self.buffer.events[#self.buffer.events + 1] = {
      t = now - (self.buffer.startedAt or now),
      duration = duration,
      spellID = spellID,
    }
    CDB:GetModule("Logger"):Debug(
      "gather +dur=%s spell=%s",
      tostring(duration),
      tostring(spellID)
    )
  end, self)
  bus:RegisterGameEvent("ENCOUNTER_TIMELINE_EVENT_ADDED")

  bus:On("ENCOUNTER_END", function()
    if self.gathering and self.buffer then
      local db = CDB:GetModule("Database")
      db.data.capture.gathers = db.data.capture.gathers or {}
      db.data.capture.gathers[#db.data.capture.gathers + 1] = self.buffer
      CDB:Print(string.format(
        "Gather stored (%d events). Dump with /cdb status or SavedVariables.",
        #(self.buffer.events or {})
      ))
      self.buffer = nil
    end
  end, self)
  bus:RegisterGameEvent("ENCOUNTER_END")
end

function capture:Scan()
  local name, _, _, _, _, _, _, instanceID = GetInstanceInfo()
  CDB:Print(string.format("zone=%s zoneID=%s (pull a boss for encounterID)", tostring(name), tostring(instanceID)))
  local last = CDB:GetModule("Database").data.capture.lastScan
  if last then
    CDB:Print(string.format(
      "Last encounter: %s id=%s zoneID=%s",
      tostring(last.encounterName),
      tostring(last.encounterID),
      tostring(last.zoneID)
    ))
  end
end

function capture:ToggleGather()
  self.gathering = not self.gathering
  CDB:Print("Gather " .. (self.gathering and "ON" or "OFF"))
end
