local _, CDB = ...

local roster = CDB:RegisterModule("Roster", {})
local util

roster.STATIC_ROLES = { "TANK", "HEALER", "DAMAGER", "DAMAGER", "DAMAGER" }
roster.ROLE_LABELS = {
  TANK = "Tank",
  HEALER = "Healer",
  DAMAGER = "DPS",
}

roster.CLASSES = {
  "DEATHKNIGHT", "DEMONHUNTER", "DRUID", "EVOKER", "HUNTER", "MAGE", "MONK",
  "PALADIN", "PRIEST", "ROGUE", "SHAMAN", "WARLOCK", "WARRIOR",
}

roster.CLASS_LABELS = {
  DEATHKNIGHT = "Death Knight",
  DEMONHUNTER = "Demon Hunter",
  DRUID = "Druid",
  EVOKER = "Evoker",
  HUNTER = "Hunter",
  MAGE = "Mage",
  MONK = "Monk",
  PALADIN = "Paladin",
  PRIEST = "Priest",
  ROGUE = "Rogue",
  SHAMAN = "Shaman",
  WARLOCK = "Warlock",
  WARRIOR = "Warrior",
}

local ROLE_MAP = {
  TANK = "TANK",
  HEALER = "HEALER",
  DAMAGER = "DAMAGER",
}

local function normalizeRole(role)
  return ROLE_MAP[role]
end

function roster:RoleLabel(role)
  return self.ROLE_LABELS[role] or tostring(role or "?")
end

function roster:ClassLabel(classFile)
  if not classFile then
    return "Select class"
  end
  return self.CLASS_LABELS[classFile] or classFile
end

function roster:CreateEmptySlot(index)
  return {
    id = "slot" .. tostring(index),
    index = index,
    class = nil,
    role = self.STATIC_ROLES[index],
    spec = nil,
    name = nil,
    guid = nil,
  }
end

function roster:CreateDefaultRoster()
  local slots = {}
  for index = 1, 5 do
    slots[index] = self:CreateEmptySlot(index)
  end
  return slots
end

-- Force the fixed Tank → Healer → DPS → DPS → DPS layout on any roster.
function roster:NormalizeRoles(slots)
  util = util or CDB:GetModule("Util")
  local result = self:CreateDefaultRoster()
  for index = 1, 5 do
    local source = type(slots) == "table" and slots[index] or nil
    if type(source) == "table" then
      result[index].class = source.class
      result[index].spec = source.spec
      result[index].name = source.name
      result[index].guid = source.guid
      if source.id then
        result[index].id = source.id
      end
    end
    result[index].role = self.STATIC_ROLES[index]
    result[index].index = index
  end
  return result
end

local function collectGroupMembers()
  local members = {}
  if type(GetNumGroupMembers) ~= "function" then
    return members
  end

  local count = GetNumGroupMembers() or 0
  local inRaid = IsInRaid and IsInRaid()
  if count == 0 then
    if UnitExists and UnitExists("player") then
      members[1] = "player"
    end
    return members
  end

  local prefix = inRaid and "raid" or "party"
  if not inRaid then
    members[#members + 1] = "player"
  end
  for index = 1, (inRaid and count or math.max(count - 1, 0)) do
    members[#members + 1] = prefix .. index
  end
  return members
end

local function readUnit(unit)
  if not UnitExists or not UnitExists(unit) then
    return nil
  end
  local _, classFile = UnitClass(unit)
  local role = UnitGroupRolesAssigned and UnitGroupRolesAssigned(unit) or "NONE"
  role = normalizeRole(role)
  -- Group role is often unset (NONE); fall back to the player's current
  -- spec role so Brewmaster is treated as a tank.
  if not role and unit == "player" and GetSpecialization and GetSpecializationRole then
    local specIndex = GetSpecialization()
    if specIndex then
      role = normalizeRole(GetSpecializationRole(specIndex))
    end
  end
  role = role or "DAMAGER"
  local info = {
    class = classFile,
    role = role,
    name = GetUnitName and GetUnitName(unit, true) or UnitName(unit),
    guid = UnitGUID(unit),
    spec = nil,
  }
  if unit == "player" and GetSpecialization and GetSpecializationInfo then
    local specIndex = GetSpecialization()
    if specIndex then
      local _, specName = GetSpecializationInfo(specIndex)
      info.spec = specName
    end
  end
  return info
end

--- Raw party/raid members (not yet forced into roster slots).
function roster:ListLiveMembers()
  local members = {}
  for _, unit in ipairs(collectGroupMembers()) do
    local info = readUnit(unit)
    if info and info.guid then
      members[#members + 1] = info
    end
  end
  return members
end

function roster:ScanLive()
  local slots = self:CreateDefaultRoster()
  local byRole = {
    TANK = {},
    HEALER = {},
    DAMAGER = {},
  }

  for _, info in ipairs(self:ListLiveMembers()) do
    local bucket = byRole[info.role] or byRole.DAMAGER
    bucket[#bucket + 1] = info
  end

  local function take(role)
    local bucket = byRole[role]
    if bucket and bucket[1] then
      return table.remove(bucket, 1)
    end
    return nil
  end

  for index = 1, 5 do
    local wanted = self.STATIC_ROLES[index]
    local info = take(wanted)
    -- Overflow: unused players of any role can fill empty DPS slots.
    if not info and wanted == "DAMAGER" then
      info = take("TANK") or take("HEALER") or take("DAMAGER")
    end
    if info then
      slots[index].class = info.class
      slots[index].spec = info.spec
      slots[index].name = info.name
      slots[index].guid = info.guid
    end
  end

  return slots
end

function roster:SetSlotClass(slots, index, classFile)
  local normalized = self:NormalizeRoles(slots)
  if not normalized[index] then
    return normalized
  end
  normalized[index].class = classFile
  -- Changing class clears stale name/guid/spec from a previous scan bind.
  normalized[index].spec = nil
  normalized[index].name = nil
  normalized[index].guid = nil
  return normalized
end

function roster:CooldownMatchesSlot(cd, slot)
  if not cd or not slot then
    return false
  end
  if cd.class and slot.class and cd.class ~= slot.class then
    return false
  end
  if cd.role and slot.role and cd.role ~= slot.role then
    return false
  end
  if cd.spec and slot.spec and cd.spec ~= slot.spec then
    return false
  end
  if cd.class and not slot.class then
    return false
  end
  return true
end

function roster:AvailableCooldowns(slots)
  local data = CDB.Data
  if not data or type(data.cooldowns) ~= "table" then
    return {}
  end
  util = CDB:GetModule("Util")
  local available = {}
  local seen = {}
  for _, slot in ipairs(slots or {}) do
    for _, cd in ipairs(data.cooldowns) do
      if self:CooldownMatchesSlot(cd, slot) and not seen[cd.token] then
        seen[cd.token] = true
        local entry = util.DeepCopy(cd)
        entry.slotId = slot.id
        available[#available + 1] = entry
      end
    end
  end
  table.sort(available, function(a, b)
    if a.category == b.category then
      return a.name < b.name
    end
    return a.category < b.category
  end)
  return available
end

function roster:FindSlotForCooldown(slots, token)
  local data = CDB.Data
  if not data then
    return nil
  end
  local cd
  for _, entry in ipairs(data.cooldowns) do
    if entry.token == token then
      cd = entry
      break
    end
  end
  if not cd then
    return nil
  end
  for _, slot in ipairs(slots or {}) do
    if self:CooldownMatchesSlot(cd, slot) then
      return slot, cd
    end
  end
  return nil, cd
end
