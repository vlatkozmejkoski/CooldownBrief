local _, CDB = ...

local database = CDB:RegisterModule("Database", {})
local util = nil

database.CURRENT_SCHEMA_VERSION = 6
database.defaults = {
  schemaVersion = 6,
  settings = {
    logLevel = "WARN",
    hudVisible = true,
    partyStrip = true,
    timelineMode = true,
    remindersEnabled = true,
    reminderGlow = true,
    -- pixel | button | autocast | proc (LibCustomGlow)
    reminderGlowStyle = "pixel",
    reminderLead = 5,
    ttsEnabled = true,
    soundEnabled = true,
    hudScale = 1,
  },
  variants = {},
  activeVariantId = nil,
  activeDungeonId = nil,
  -- last-selected profile id per dungeon (multiple groups / comps)
  activeVariantByDungeon = {},
  boundPlan = nil,
  acks = {},
  ui = {
    planner = { point = "CENTER", relativePoint = "CENTER", x = 0, y = 80 },
    -- ECP-style: vertical strip on the right
    hud = { point = "RIGHT", relativePoint = "RIGHT", x = -60, y = 40, width = 64, height = 315, scale = 1 },
    reminders = { point = "CENTER", relativePoint = "CENTER", x = 0, y = 140, iconSize = 56, scale = 1 },
  },
  capture = {
    lastScan = nil,
    gathers = {},
  },
}

local function copy(value)
  util = util or CDB:GetModule("Util")
  return util.DeepCopy(value)
end

function database:Initialize(savedVariables)
  local source = type(savedVariables) == "table" and savedVariables or {}
  local data = copy(self.defaults)
  data.schemaVersion = self.CURRENT_SCHEMA_VERSION

  -- v6: true ECP rail layout and right-side position.
  local sourceVersion = tonumber(source.schemaVersion) or 0
  local resetOnUpgrade = sourceVersion < 6
    and { timelineMode = true, partyStrip = true }
    or {}

  if type(source.settings) == "table" then
    for key, value in pairs(source.settings) do
      if
        data.settings[key] ~= nil
        and type(value) == type(data.settings[key])
        and not resetOnUpgrade[key]
      then
        data.settings[key] = value
      end
    end
  end
  if type(source.variants) == "table" then
    data.variants = copy(source.variants)
  end
  if type(source.activeVariantId) == "string" then
    data.activeVariantId = source.activeVariantId
  end
  if type(source.activeDungeonId) == "string" then
    data.activeDungeonId = source.activeDungeonId
  end
  if type(source.activeVariantByDungeon) == "table" then
    data.activeVariantByDungeon = copy(source.activeVariantByDungeon)
  end
  if type(source.boundPlan) == "table" then
    data.boundPlan = copy(source.boundPlan)
  end

  -- Migrate v1 → remember dungeon from the active variant.
  if data.activeVariantId and data.variants[data.activeVariantId] then
    local active = data.variants[data.activeVariantId]
    if type(active.dungeonId) == "string" then
      data.activeDungeonId = data.activeDungeonId or active.dungeonId
      if not data.activeVariantByDungeon[active.dungeonId] then
        data.activeVariantByDungeon[active.dungeonId] = active.id
      end
    end
  end
  if type(source.acks) == "table" then
    data.acks = copy(source.acks)
  end
  if type(source.ui) == "table" then
    if type(source.ui.planner) == "table" then
      data.ui.planner = copy(source.ui.planner)
    end
    if type(source.ui.hud) == "table" and sourceVersion >= 6 then
      data.ui.hud = copy(source.ui.hud)
    end
    if type(source.ui.reminders) == "table" then
      data.ui.reminders = copy(source.ui.reminders)
    end
  end
  if type(source.capture) == "table" then
    data.capture = copy(source.capture)
  end

  self.data = data
  _G.CooldownBriefDB = data
  CDB.db = data
  return data
end

function database:GetSetting(name)
  return self.data and self.data.settings and self.data.settings[name]
end

function database:SetSetting(name, value)
  if not self.data or self.data.settings[name] == nil then
    return false
  end
  self.data.settings[name] = value
  CDB:GetModule("EventBus"):Emit("CDB_SETTING_CHANGED", name, value)
  return true
end

function database:GetVariants()
  return self.data and self.data.variants or {}
end

function database:GetVariant(id)
  local variants = self:GetVariants()
  return variants[id]
end

function database:SaveVariant(variant)
  assert(type(variant) == "table" and type(variant.id) == "string", "invalid variant")
  self.data.variants[variant.id] = copy(variant)
  self:SetActiveVariantId(variant.id)
  return self.data.variants[variant.id]
end

function database:DeleteVariant(id)
  if self.data.variants[id] then
    local dungeonId = self.data.variants[id].dungeonId
    self.data.variants[id] = nil
    if self.data.activeVariantId == id then
      self.data.activeVariantId = nil
    end
    if dungeonId and self.data.activeVariantByDungeon[dungeonId] == id then
      self.data.activeVariantByDungeon[dungeonId] = nil
    end
    CDB:GetModule("EventBus"):Emit("CDB_VARIANT_CHANGED", id)
  end
end

function database:GetActiveVariantId()
  return self.data and self.data.activeVariantId
end

function database:SetActiveVariantId(id)
  self.data.activeVariantId = id
  local variant = id and self.data.variants[id]
  if variant and type(variant.dungeonId) == "string" then
    self.data.activeDungeonId = variant.dungeonId
    self.data.activeVariantByDungeon[variant.dungeonId] = id
  end
  -- A lock snapshot only describes the profile it was taken from. Switching
  -- profiles retires it, otherwise it silently outranks the new selection.
  local bound = self.data.boundPlan
  if bound and id and bound.id ~= id then
    self.data.boundPlan = nil
    CDB:GetModule("EventBus"):Emit("CDB_BOUND_PLAN_CHANGED")
  end
  CDB:GetModule("EventBus"):Emit("CDB_VARIANT_CHANGED", id)
end

function database:GetActiveDungeonId()
  return self.data and self.data.activeDungeonId
end

function database:SetActiveDungeonId(dungeonId)
  self.data.activeDungeonId = dungeonId
end

function database:GetActiveVariantIdForDungeon(dungeonId)
  if not dungeonId or not self.data then
    return nil
  end
  return self.data.activeVariantByDungeon[dungeonId]
end

function database:SetBoundPlan(plan)
  self.data.boundPlan = plan and copy(plan) or nil
  CDB:GetModule("EventBus"):Emit("CDB_BOUND_PLAN_CHANGED")
end

function database:GetBoundPlan()
  return self.data and self.data.boundPlan
end

function database:SetAcks(acks)
  self.data.acks = copy(acks or {})
end

function database:GetAcks()
  return self.data and self.data.acks or {}
end

function database:SetUIPosition(name, position)
  if name ~= "planner" and name ~= "hud" and name ~= "reminders" then
    return
  end
  local prev = self.data.ui[name] or {}
  self.data.ui[name] = {
    point = position.point,
    relativePoint = position.relativePoint,
    x = position.x,
    y = position.y,
    width = prev.width,
    height = prev.height,
    iconSize = prev.iconSize,
    scale = prev.scale,
  }
end

function database:SetUISize(name, size)
  if name ~= "hud" and name ~= "reminders" then
    return
  end
  local prev = self.data.ui[name] or {}
  if type(size) ~= "table" then
    return
  end
  if type(size.width) == "number" then
    prev.width = size.width
  end
  if type(size.height) == "number" then
    prev.height = size.height
  end
  if type(size.iconSize) == "number" then
    prev.iconSize = size.iconSize
  end
  if type(size.scale) == "number" then
    prev.scale = size.scale
  end
  -- Keep existing anchors if this entry was size-only.
  if not prev.point then
    local defaults = self.defaults.ui[name] or {}
    prev.point = defaults.point
    prev.relativePoint = defaults.relativePoint
    prev.x = defaults.x
    prev.y = defaults.y
  end
  self.data.ui[name] = prev
end

function database:GetUISettings()
  return copy(self.data.ui)
end
