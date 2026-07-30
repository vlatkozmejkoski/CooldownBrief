local _, CDB = ...

local plans = CDB:RegisterModule("Plans", {})
local util

local function uid()
  return string.format(
    "v-%d-%d",
    time and time() or os.time(),
    math.random(1000, 9999)
  )
end

local function now()
  return time and time() or os.time()
end

local function dungeonDisplayName(dungeonId)
  local dungeon = CDB:GetModule("Planner.Occurrences"):GetDungeon(dungeonId)
  return (dungeon and dungeon.name) or dungeonId or "New plan"
end

function plans:CreateVariant(dungeonId, name, rosterSlots)
  util = util or CDB:GetModule("Util")
  local roster = CDB:GetModule("Roster")
  dungeonId = dungeonId or "WINDRUNNER_SPIRE"
  local variant = {
    id = uid(),
    name = name or dungeonDisplayName(dungeonId),
    dungeonId = dungeonId,
    rosterSlots = roster:NormalizeRoles(rosterSlots or roster:CreateDefaultRoster()),
    assignments = {},
    bindings = {},
    createdAt = now(),
    updatedAt = now(),
  }
  CDB:GetModule("Database"):SaveVariant(variant)
  return variant
end

function plans:GetActive()
  local db = CDB:GetModule("Database")
  local id = db:GetActiveVariantId()
  if not id then
    return nil
  end
  local variant = db:GetVariant(id)
  if variant then
    local roster = CDB:GetModule("Roster")
    variant.rosterSlots = roster:NormalizeRoles(variant.rosterSlots)
  end
  return variant
end

function plans:ListProfiles(dungeonId)
  local result = {}
  for _, variant in pairs(CDB:GetModule("Database"):GetVariants()) do
    if not dungeonId or variant.dungeonId == dungeonId then
      result[#result + 1] = variant
    end
  end
  table.sort(result, function(a, b)
    local au, bu = a.updatedAt or 0, b.updatedAt or 0
    if au == bu then
      return (a.name or "") < (b.name or "")
    end
    return au > bu
  end)
  return result
end

function plans:SelectProfile(variantId)
  local db = CDB:GetModule("Database")
  local variant = db:GetVariant(variantId)
  if not variant then
    return nil
  end
  db:SetActiveVariantId(variant.id)
  return self:GetActive()
end

function plans:SelectDungeon(dungeonId)
  local db = CDB:GetModule("Database")
  db:SetActiveDungeonId(dungeonId)

  local remembered = db:GetActiveVariantIdForDungeon(dungeonId)
  if remembered and db:GetVariant(remembered) then
    return self:SelectProfile(remembered)
  end

  local profiles = self:ListProfiles(dungeonId)
  if profiles[1] then
    return self:SelectProfile(profiles[1].id)
  end

  return self:CreateVariant(dungeonId, dungeonDisplayName(dungeonId))
end

function plans:EnsureActive(dungeonId)
  local db = CDB:GetModule("Database")
  local active = self:GetActive()

  if dungeonId then
    if active and active.dungeonId == dungeonId then
      return active
    end
    return self:SelectDungeon(dungeonId)
  end

  if active then
    return active
  end

  local preferred = db:GetActiveDungeonId() or "WINDRUNNER_SPIRE"
  return self:SelectDungeon(preferred)
end

function plans:CreateProfile(dungeonId, name)
  dungeonId = dungeonId or (self:GetActive() and self:GetActive().dungeonId) or "WINDRUNNER_SPIRE"
  return self:CreateVariant(dungeonId, name or "New profile")
end

function plans:RenameProfile(variantId, name)
  local db = CDB:GetModule("Database")
  local variant = db:GetVariant(variantId)
  if not variant or type(name) ~= "string" or name == "" then
    return nil
  end
  variant.name = name
  variant.updatedAt = now()
  db:SaveVariant(variant)
  return variant
end

function plans:DeleteProfile(variantId)
  local db = CDB:GetModule("Database")
  local variant = db:GetVariant(variantId)
  if not variant then
    return nil
  end

  local dungeonId = variant.dungeonId
  local wasActive = db:GetActiveVariantId() == variantId
  db:DeleteVariant(variantId)

  local remaining = self:ListProfiles(dungeonId)
  if #remaining == 0 then
    local created = self:CreateVariant(dungeonId, dungeonDisplayName(dungeonId))
    return created, true
  end

  if wasActive then
    return self:SelectProfile(remaining[1].id), false
  end

  return remaining[1], false
end

function plans:DuplicateProfile(variantId, name)
  util = util or CDB:GetModule("Util")
  local source = CDB:GetModule("Database"):GetVariant(variantId)
  if not source then
    return nil
  end
  local copy = util.DeepCopy(source)
  copy.id = uid()
  copy.name = name or ((source.name or "Profile") .. " (copy)")
  copy.createdAt = now()
  copy.updatedAt = now()
  CDB:GetModule("Database"):SaveVariant(copy)
  return copy
end

function plans:SetRoster(rosterSlots)
  local variant = self:EnsureActive()
  local roster = CDB:GetModule("Roster")
  variant.rosterSlots = roster:NormalizeRoles(rosterSlots)
  variant.updatedAt = now()
  CDB:GetModule("Database"):SaveVariant(variant)
  return variant
end

function plans:SetSlotClass(index, classFile)
  local variant = self:EnsureActive()
  local roster = CDB:GetModule("Roster")
  variant.rosterSlots = roster:SetSlotClass(variant.rosterSlots, index, classFile)
  variant.updatedAt = now()
  CDB:GetModule("Database"):SaveVariant(variant)
  CDB:GetModule("EventBus"):Emit("CDB_VARIANT_CHANGED", variant.id)
  return variant
end

function plans:Assign(occurrence, token, slotId)
  local variant = self:EnsureActive()
  util = util or CDB:GetModule("Util")
  local readiness = CDB:GetModule("Planner.Readiness")
  local roster = CDB:GetModule("Roster")

  if not slotId then
    local slot = roster:FindSlotForCooldown(variant.rosterSlots, token)
    slotId = slot and slot.id
  end

  local assignment = {
    occurrenceId = occurrence.id,
    bossId = occurrence.bossId,
    spellID = occurrence.spellID,
    token = token,
    slotId = slotId,
    time = occurrence.time,
    defTime = occurrence.defTime,
    label = occurrence.label,
  }

  local ready = readiness:IsReady(
    variant.assignments,
    assignment.occurrenceId,
    assignment.token,
    assignment.slotId,
    assignment.defTime
  )
  if not ready then
    return nil, "cooldown not ready"
  end

  -- replace existing same occurrence+token
  local nextAssignments = {}
  for _, existing in ipairs(variant.assignments) do
    if not (existing.occurrenceId == assignment.occurrenceId and existing.token == assignment.token) then
      nextAssignments[#nextAssignments + 1] = existing
    end
  end
  nextAssignments[#nextAssignments + 1] = assignment
  variant.assignments = nextAssignments
  variant.updatedAt = now()
  CDB:GetModule("Database"):SaveVariant(variant)
  CDB:GetModule("EventBus"):Emit("CDB_ASSIGNMENTS_CHANGED", variant.id)
  return assignment
end

function plans:Unassign(occurrenceId, token)
  local variant = self:EnsureActive()
  local nextAssignments = {}
  for _, existing in ipairs(variant.assignments) do
    if existing.occurrenceId ~= occurrenceId or (token and existing.token ~= token) then
      nextAssignments[#nextAssignments + 1] = existing
    end
  end
  variant.assignments = nextAssignments
  variant.updatedAt = now()
  CDB:GetModule("Database"):SaveVariant(variant)
  CDB:GetModule("EventBus"):Emit("CDB_ASSIGNMENTS_CHANGED", variant.id)
end

function plans:AssignmentsForBoss(bossId)
  local variant = self:GetActive()
  local result = {}
  if not variant then
    return result
  end
  for _, assignment in ipairs(variant.assignments) do
    if assignment.bossId == bossId then
      result[#result + 1] = assignment
    end
  end
  return result
end

function plans:ImportVariant(variant)
  util = util or CDB:GetModule("Util")
  local copy = util.DeepCopy(variant)
  copy.id = uid()
  copy.name = (copy.name or "Imported") .. " (import)"
  copy.updatedAt = now()
  CDB:GetModule("Database"):SaveVariant(copy)
  return copy
end

function plans:GetDiagnostics()
  local variant = self:GetActive()
  if not variant then
    return {}
  end
  local occ = CDB:GetModule("Planner.Occurrences")
  local dungeon = occ:GetDungeon(variant.dungeonId)
  local byBoss = occ:GenerateForDungeon(dungeon)
  return CDB:GetModule("Planner.Diagnostics"):Analyze(variant, byBoss)
end
