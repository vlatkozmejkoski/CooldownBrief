local _, CDB = ...

local runtime = CDB:RegisterModule("Runtime.Controller", {})

function runtime:Initialize()
  self.active = false
  self.testMode = false
  self.pullTime = nil
  self.queue = {}
  self.recognized = {}
  self.boss = nil
  self.announced = {}
  local bus = CDB:GetModule("EventBus")

  bus:On("ENCOUNTER_START", function(encounterID)
    self:StartEncounter(encounterID)
  end, self)
  bus:RegisterGameEvent("ENCOUNTER_START")

  bus:On("ENCOUNTER_END", function()
    self:Stop()
  end, self)
  bus:RegisterGameEvent("ENCOUNTER_END")

  bus:On("ENCOUNTER_TIMELINE_EVENT_ADDED", function(eventInfo)
    if not self.active then
      return
    end
    local spellID = CDB:GetModule("Runtime.Matcher"):MatchEvent(eventInfo)
    if spellID then
      self.recognized[#self.recognized + 1] = {
        spellID = spellID,
        at = GetTime and GetTime() or 0,
      }
      self:Refresh()
    end
  end, self)
  bus:RegisterGameEvent("ENCOUNTER_TIMELINE_EVENT_ADDED")

  if type(CreateFrame) == "function" then
    self.ticker = CreateFrame("Frame")
    self.ticker:SetScript("OnUpdate", function(_, elapsed)
      self.elapsed = (self.elapsed or 0) + elapsed
      if self.elapsed < 0.05 then
        return
      end
      self.elapsed = 0
      if self.active then
        self:Refresh()
      end
    end)
  end
end

--- Prefer the live saved profile so planner edits apply immediately.
--- If this profile is the locked one, keep its bindings from the bound snapshot.
function runtime:LivePlan(plan)
  if not plan then
    return nil
  end
  local db = CDB:GetModule("Database")
  local live = plan.id and db:GetVariant(plan.id) or plan
  if not live then
    return plan
  end
  local bound = db:GetBoundPlan()
  if bound and bound.id == live.id and type(bound.bindings) == "table" and next(bound.bindings) then
    local copy = CDB:GetModule("Util").DeepCopy(live)
    copy.bindings = bound.bindings
    copy.lockedAt = bound.lockedAt
    return copy
  end
  return live
end

function runtime:GetPlan()
  if self.active and self.plan then
    return self.plan
  end
  local db = CDB:GetModule("Database")
  local active = CDB:GetModule("Plans"):GetActive()
  if active then
    return self:LivePlan(active)
  end
  return self:LivePlan(db:GetBoundPlan())
end

function runtime:ResolveBoss(plan, encounterID)
  if not plan or not plan.dungeonId then
    return nil
  end
  local occ = CDB:GetModule("Planner.Occurrences")
  local dungeon = occ:GetDungeon(plan.dungeonId)
  -- GetDungeon falls back to the first dungeon, so verify the id really matches.
  if not dungeon or dungeon.id ~= plan.dungeonId then
    return nil
  end
  for _, candidate in ipairs(dungeon.bosses or {}) do
    if candidate.id == encounterID then
      return candidate
    end
  end
  return nil
end

--- Active profile wins. A stale Lock snapshot must not override the profile
--- you just edited in the planner.
function runtime:FindPlanForEncounter(encounterID)
  local db = CDB:GetModule("Database")
  local plans = CDB:GetModule("Plans")
  local candidates = { plans:GetActive(), db:GetBoundPlan() }
  for _, plan in ipairs(candidates) do
    local boss = self:ResolveBoss(plan, encounterID)
    if boss then
      return self:LivePlan(plan), boss
    end
  end
  for _, variant in ipairs(plans:ListProfiles()) do
    local boss = self:ResolveBoss(variant, encounterID)
    if boss then
      return self:LivePlan(variant), boss
    end
  end
  return nil, nil
end

function runtime:StartEncounter(encounterID)
  local plan, boss = self:FindPlanForEncounter(encounterID)
  if not plan or not boss then
    CDB:Print(string.format(
      "No profile covers encounter %s — HUD stays idle.",
      tostring(encounterID)
    ))
    return
  end

  CDB:GetModule("Runtime.Matcher"):Reset(boss)
  self.active = true
  self.testMode = false
  self.plan = plan
  self.boss = boss
  self.pullTime = GetTime and GetTime() or 0
  self.recognized = {}
  self.announced = {}
  self.queue = self:QueueForBoss(plan, boss)
  CDB:GetModule("Runtime.HUD"):Show()
  self:Refresh()
  CDB:Print(string.format(
    "Tracking %s — profile '%s' (%d of your cooldowns).",
    tostring(boss.name),
    tostring(plan.name),
    #self.queue
  ))
  if #self.queue == 0 then
    CDB:Print("No cooldowns assigned to you on this boss — reminders stay hidden.")
  end
end

--- Only this boss matters in combat; other bosses' times would fire early.
function runtime:QueueForBoss(plan, boss)
  local mine = CDB:GetModule("Bind"):MyAssignments(plan)
  if not boss then
    return mine
  end
  local filtered = {}
  for _, assignment in ipairs(mine) do
    if assignment.bossId == boss.id then
      filtered[#filtered + 1] = assignment
    end
  end
  return filtered
end

function runtime:StartTest()
  local plan = self:GetPlan()
  if not plan then
    CDB:Print("No active/bound plan to test.")
    return
  end
  local frame = CDB:GetModule("UI.PlannerFrame")
  local bossId = frame and frame.selectedBossId
  local occ = CDB:GetModule("Planner.Occurrences")
  local boss = bossId and select(1, occ:GetBoss(plan.dungeonId, bossId))
  if not boss then
    local dungeon = occ:GetDungeon(plan.dungeonId)
    boss = dungeon and dungeon.bosses and dungeon.bosses[1]
  end
  CDB:GetModule("Runtime.Matcher"):Reset(boss)
  self.active = true
  self.testMode = true
  self.plan = plan
  self.boss = boss
  self.pullTime = GetTime and GetTime() or 0
  self.recognized = {}
  self.announced = {}
  self.queue = CDB:GetModule("Bind"):MyAssignments(plan)
  if boss then
    local filtered = {}
    for _, assignment in ipairs(self.queue) do
      if assignment.bossId == boss.id then
        filtered[#filtered + 1] = assignment
      end
    end
    self.queue = filtered
  end
  CDB:GetModule("Runtime.HUD"):Show()
  self:Refresh()
  CDB:Print("Test simulation started for " .. tostring(boss and boss.name or "boss"))
end

function runtime:Stop()
  self.active = false
  self.testMode = false
  self.boss = nil
  self.plan = nil
  local hud = CDB:GetModule("Runtime.HUD")
  if hud.preview then
    return
  end
  hud:Update({ events = {}, reminders = {}, message = "Encounter ended" })
  hud:Hide()
end

function runtime:Elapsed()
  if not self.pullTime then
    return 0
  end
  return (GetTime and GetTime() or 0) - self.pullTime
end

function runtime:AssignmentMeta(plan, assignment, mySlots)
  local readiness = CDB:GetModule("Planner.Readiness")
  local cd = readiness:GetCooldown(assignment.token)
  local binding = plan.bindings and plan.bindings[assignment.slotId]
  local slot
  for _, candidate in ipairs(plan.rosterSlots or {}) do
    if candidate.id == assignment.slotId then
      slot = candidate
      break
    end
  end
  local name = binding and binding.name
  if name and name:find("-", 1, true) then
    name = name:match("^[^-]+") or name
  end
  if not name or name == "" then
    name = slot and slot.role or "?"
  end
  return {
    token = assignment.token,
    spellID = cd and cd.spellID,
    mine = assignment.slotId and mySlots[assignment.slotId] and true or false,
    name = name,
    class = (binding and binding.class) or (slot and slot.class),
  }
end

function runtime:BuildEvents(plan, elapsed)
  local events = {}
  if not plan or not self.boss then
    return events
  end

  local occ = CDB:GetModule("Planner.Occurrences")
  local occurrences = occ:GenerateForBoss(self.boss)
  local byOcc = {}
  for _, assignment in ipairs(plan.assignments or {}) do
    if assignment.bossId == self.boss.id then
      local list = byOcc[assignment.occurrenceId]
      if not list then
        list = {}
        byOcc[assignment.occurrenceId] = list
      end
      list[#list + 1] = assignment
    end
  end

  local mySlots = CDB:GetModule("Bind"):MySlotIds(plan)
  for _, occurrence in ipairs(occurrences) do
    local at = occurrence.defTime or occurrence.time or 0
    if at >= elapsed - 1 and at <= elapsed + 30 then
      local assignments = {}
      for _, assignment in ipairs(byOcc[occurrence.id] or {}) do
        assignments[#assignments + 1] = self:AssignmentMeta(plan, assignment, mySlots)
      end
      events[#events + 1] = {
        eta = at - elapsed,
        time = at,
        label = occurrence.label or occurrence.customName or occurrence.name,
        spellID = occurrence.spellID,
        occurrenceId = occurrence.id,
        assignments = assignments,
      }
    end
  end

  table.sort(events, function(a, b)
    return a.time < b.time
  end)

  -- keep soonest events for bottom-up layout (trim oldest/future excess)
  while #events > 8 do
    table.remove(events)
  end
  return events
end

function runtime:BuildReminders(elapsed, lead)
  local reminders = {}
  for _, assignment in ipairs(self.queue or {}) do
    local at = assignment.defTime or assignment.time or 0
    local eta = at - elapsed
    -- Linger briefly past the cast so "NOW" is actually readable.
    if eta > -1.5 and eta <= lead then
      local cd = CDB:GetModule("Planner.Readiness"):GetCooldown(assignment.token)
      reminders[#reminders + 1] = {
        eta = math.max(0, eta),
        token = assignment.token,
        spellID = cd and cd.spellID,
        label = assignment.label,
        occurrenceId = assignment.occurrenceId,
      }
      self:Announce(assignment, eta)
    end
  end
  table.sort(reminders, function(a, b)
    return a.eta < b.eta
  end)
  return reminders
end

function runtime:Refresh()
  if CDB:GetModule("Runtime.HUD").preview then
    return
  end

  local elapsed = self:Elapsed()
  local db = CDB:GetModule("Database")
  local plan = self:GetPlan()
  local lead = tonumber(db:GetSetting("reminderLead")) or 5
  if lead < 1 then
    lead = 1
  elseif lead > 10 then
    lead = 10
  end

  if plan and self.boss then
    self.queue = self:QueueForBoss(plan, self.boss)
  end

  local nextAssignment
  for _, assignment in ipairs(self.queue or {}) do
    local at = assignment.defTime or assignment.time or 0
    if at >= elapsed - 0.2 then
      nextAssignment = assignment
      break
    end
  end

  local eta = nextAssignment and ((nextAssignment.defTime or nextAssignment.time) - elapsed) or nil
  local unbound = false
  if plan and nextAssignment and plan.bindings and not plan.bindings[nextAssignment.slotId] then
    unbound = true
  end

  local notReady = false
  if nextAssignment and type(C_Spell) == "table" and C_Spell.GetSpellCooldown then
    local cd = CDB:GetModule("Planner.Readiness"):GetCooldown(nextAssignment.token)
    if cd then
      local info = C_Spell.GetSpellCooldown(cd.spellID)
      local duration = CDB:GetModule("Util").ReadableNumber(info and info.duration)
      if duration and duration > 1.5 then
        notReady = true
      end
    end
  end

  local events = self:BuildEvents(plan, elapsed)
  local reminders = db:GetSetting("remindersEnabled") and self:BuildReminders(elapsed, lead) or {}

  CDB:GetModule("Runtime.HUD"):Update({
    next = nextAssignment,
    eta = eta,
    notReady = notReady,
    unbound = unbound,
    events = events,
    reminders = reminders,
    message = nextAssignment and nil or "No upcoming personal CDs",
  })
end

function runtime:Speak(text)
  if not text or text == "" then
    return false
  end
  local db = CDB:GetModule("Database")
  if not db:GetSetting("ttsEnabled") then
    return false
  end
  if not (C_VoiceChat and C_VoiceChat.SpeakText) then
    CDB:Print("TTS unavailable (C_VoiceChat.SpeakText missing).")
    return false
  end

  local voice = 0
  if C_TTSSettings and C_TTSSettings.GetVoiceOptionID then
    local voiceType = Enum and Enum.TtsVoiceType and Enum.TtsVoiceType.Standard or 0
    local id = C_TTSSettings.GetVoiceOptionID(voiceType)
    if type(id) == "number" then
      voice = id
    end
  elseif C_VoiceChat.GetTtsVoices then
    local voices = C_VoiceChat.GetTtsVoices()
    if type(voices) == "table" and voices[1] and type(voices[1].voiceID) == "number" then
      voice = voices[1].voiceID
    end
  end

  local rate = 0
  local volume = 100
  if C_TTSSettings then
    if C_TTSSettings.GetSpeechRate then
      rate = C_TTSSettings.GetSpeechRate() or 0
    end
    if C_TTSSettings.GetSpeechVolume then
      local settingVolume = C_TTSSettings.GetSpeechVolume()
      if type(settingVolume) == "number" and settingVolume > 0 then
        volume = settingVolume
      end
    end
  end

  -- Midnight 12.0+: SpeakText(voiceID, text, rate, volume [, overlap])
  -- Legacy:         SpeakText(voiceID, text, destination, rate, volume)
  -- Calling the legacy order on Midnight "succeeds" but sets volume=0 → silence.
  -- Always try the Midnight signature first.
  local ok, err = pcall(C_VoiceChat.SpeakText, voice, text, rate, volume, false)
  if not ok then
    local dest = Enum
      and Enum.VoiceTtsDestination
      and (Enum.VoiceTtsDestination.LocalPlayback or Enum.VoiceTtsDestination.QueuedLocalPlayback)
      or 1
    ok, err = pcall(C_VoiceChat.SpeakText, voice, text, dest, rate, volume)
  end

  if not ok then
    CDB:Print("TTS failed: " .. tostring(err))
    return false
  end
  return true
end

function runtime:Announce(assignment, eta)
  local base = tostring(assignment.occurrenceId) .. ":" .. tostring(assignment.token)
  local phase = (eta and eta > 1.2) and "lead" or "now"
  local key = base .. ":" .. phase
  self.announced = self.announced or {}
  if self.announced[key] then
    return
  end
  self.announced[key] = true

  local cd = CDB:GetModule("Planner.Readiness"):GetCooldown(assignment.token)
  local short = (cd and (cd.short or cd.name)) or assignment.token
  local text
  if phase == "lead" then
    text = string.format("%s in %d", short, math.max(1, math.floor((eta or 0) + 0.5)))
  else
    text = short .. " now"
  end

  self:Speak(text)
  local db = CDB:GetModule("Database")
  if db:GetSetting("soundEnabled") and PlaySound then
    pcall(PlaySound, 5274)
  end
  CDB:Print(text .. " (" .. tostring(assignment.label) .. ")")
end
