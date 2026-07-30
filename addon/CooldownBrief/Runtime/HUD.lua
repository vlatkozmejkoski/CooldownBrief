local _, CDB = ...

local hud = CDB:RegisterModule("Runtime.HUD", {})

local MAX_EVENTS = 8
local MAX_CDS = 4
local REMINDER_SIZE = 56
local LABEL_W = 90
local BOSS_ICON = 26
local CD_ICON = 24
-- Rail width fits boss icon + line + assigned CD. Labels hang outside to the left.
local TIMELINE_W = 64
local TIMELINE_H = 315
local TIMELINE_WINDOW = 30
local TIMELINE_PAD = 18
local SCALE_MIN = 0.35
local SCALE_MAX = 2.5
local WHITE8X8 = "Interface\\Buttons\\WHITE8x8"

local function theme()
  return CDB:GetModule("UI.Theme")
end

local function classRGB(classFile)
  local c = RAID_CLASS_COLORS and classFile and RAID_CLASS_COLORS[classFile]
  if c then
    return c.r, c.g, c.b
  end
  return 0.85, 0.85, 0.85
end

local function applyPosition(frame, key, fallback)
  local ui = CDB:GetModule("Database"):GetUISettings()
  local pos = (ui and ui[key]) or fallback
  frame:ClearAllPoints()
  frame:SetPoint(
    pos.point or "CENTER",
    UIParent,
    pos.relativePoint or "CENTER",
    pos.x or 0,
    pos.y or 0
  )
end

local function makeMovable(frame, positionKey, handle)
  local db = CDB:GetModule("Database")
  frame:SetMovable(true)
  frame:SetClampedToScreen(false)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  local target = handle or frame
  target:EnableMouse(true)
  target:RegisterForDrag("LeftButton")
  target:SetScript("OnDragStart", function()
    if hud.unlocked then
      frame:StartMoving()
    end
  end)
  target:SetScript("OnDragStop", function()
    frame:StopMovingOrSizing()
    if not hud.unlocked then
      return
    end
    local point, _, relativePoint, x, y = frame:GetPoint(1)
    db:SetUIPosition(positionKey, {
      point = point,
      relativePoint = relativePoint,
      x = x,
      y = y,
    })
  end)
end

local function clamp(value, minValue, maxValue)
  if value < minValue then
    return minValue
  end
  if value > maxValue then
    return maxValue
  end
  return value
end

--- Corner grip: drag to resize. Shown only while the HUD is unlocked/previewing.
local function makeResizable(frame, opts)
  local grip = CreateFrame("Button", nil, frame)
  grip:SetSize(16, 16)
  grip:SetPoint("BOTTOMRIGHT", 3, -3)
  grip:SetFrameLevel((frame:GetFrameLevel() or 1) + 8)
  grip:EnableMouse(true)
  grip:Hide()

  local tex = grip:CreateTexture(nil, "OVERLAY")
  tex:SetAllPoints()
  tex:SetColorTexture(1, 0.9, 0.3, 0.9)
  grip.tex = tex

  local tip = grip:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  tip:SetPoint("BOTTOMRIGHT", grip, "TOPRIGHT", 0, 2)
  tip:SetText("resize")
  tip:SetTextColor(1, 0.9, 0.3, 1)
  tip:Hide()
  grip.tip = tip

  grip:SetScript("OnEnter", function(self)
    self.tip:Show()
  end)
  grip:SetScript("OnLeave", function(self)
    if not self._resizing then
      self.tip:Hide()
    end
  end)

  grip:SetScript("OnMouseDown", function(self, button)
    if button ~= "LeftButton" or not hud.unlocked then
      return
    end
    self._resizing = true
    self._startX, self._startY = GetCursorPosition()
    self._startW = frame:GetWidth()
    self._startH = frame:GetHeight()
    self._uiScale = frame:GetEffectiveScale() or 1
    self.tip:Show()
  end)

  grip:SetScript("OnMouseUp", function(self)
    if not self._resizing then
      return
    end
    self._resizing = false
    self.tip:Hide()
    if opts.onResizeEnd then
      if opts.uniform then
        local scale = (frame.layout and frame.layout.scale)
          or frame.scale
          or ((frame:GetHeight() or opts.baseHeight) / (opts.baseHeight or 1))
        opts.onResizeEnd(scale)
      else
        opts.onResizeEnd(frame:GetWidth(), frame:GetHeight())
      end
    end
  end)

  grip:SetScript("OnUpdate", function(self)
    if not self._resizing then
      return
    end
    local x, y = GetCursorPosition()
    local dx = (x - self._startX) / self._uiScale
    local dy = (self._startY - y) / self._uiScale
    if opts.uniform then
      local baseW = opts.baseWidth or self._startW
      local baseH = opts.baseHeight or self._startH
      local scale = ((self._startW + dx) / baseW + (self._startH + dy) / baseH) / 2
      scale = clamp(scale, opts.minScale or SCALE_MIN, opts.maxScale or SCALE_MAX)
      if opts.onResize then
        opts.onResize(scale)
      end
    else
      local width = clamp(self._startW + dx, opts.minWidth or 40, opts.maxWidth or 400)
      local height = clamp(self._startH + dy, opts.minHeight or 40, opts.maxHeight or 800)
      if opts.onResize then
        opts.onResize(width, height)
      end
    end
  end)

  frame.resizeGrip = grip
  return grip
end

local function setFontSize(fontString, size, flags)
  if not fontString or not fontString.GetFont then
    return
  end
  local path, _, existingFlags = fontString:GetFont()
  if path then
    fontString:SetFont(path, size, flags or existingFlags or "OUTLINE")
  end
end

--- Icons stay inside the rail; labels hang outside to the left (ECP-style).
--- Multiple assignments stack vertically in one column to the right of the line.
local function timelineRailX(width)
  return width / 2
end

local function stackHeight(cd, cdCount)
  cdCount = math.max(1, cdCount or 1)
  return cdCount * cd + math.max(0, cdCount - 1) * 2
end

local function layoutTimelineRow(row, railX, boss, cd, labelW, cdCount)
  cdCount = math.max(1, cdCount or 1)
  local stackH = stackHeight(cd, cdCount)
  local rowH = math.max(boss, stackH)
  row:SetHeight(rowH)

  row.bossIcon:ClearAllPoints()
  row.bossIcon:SetSize(boss, boss)
  row.bossIcon:SetPoint("RIGHT", row, "LEFT", railX - 2, 0)

  row.label:ClearAllPoints()
  row.label:SetWidth(labelW)
  row.label:SetJustifyH("RIGHT")
  -- Outside the purple rail, snug against the boss icon.
  row.label:SetPoint("RIGHT", row.bossIcon, "LEFT", -4, 0)

  -- Vertical stack centered on the row (and boss icon).
  local top = stackH / 2
  for cdIndex, cdFrame in ipairs(row.cds) do
    cdFrame:SetSize(cd, cd)
    cdFrame:ClearAllPoints()
    local y = top - (cdIndex - 0.5) * cd - (cdIndex - 1) * 2
    cdFrame:SetPoint("CENTER", row, "LEFT", railX + 2 + cd / 2, y)
  end
end

local function createIcon(parent, size)
  local icon = parent:CreateTexture(nil, "ARTWORK")
  icon:SetSize(size, size)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  return icon
end

-- Blizzard button/proc glow: no tint (nil) — yellow is baked into IconAlert / proc atlases.
-- Pixel/autocast: LibCustomGlow default yellow {0.95, 0.95, 0.32, 1}.
local PIXEL_GLOW_COLOR = { 0.95, 0.95, 0.32, 1 }

local function glowLib()
  return LibStub and LibStub("LibCustomGlow-1.0", true) or nil
end

local function stopGlow(frame)
  local LCG = glowLib()
  if not LCG or not frame then
    return
  end
  LCG.PixelGlow_Stop(frame)
  LCG.AutoCastGlow_Stop(frame)
  LCG.ButtonGlow_Stop(frame)
  LCG.ProcGlow_Stop(frame)
  frame._cdbGlow = nil
end

local function startGlow(frame, styleOverride)
  local LCG = glowLib()
  if not LCG or not frame then
    return
  end
  local style = styleOverride
    or CDB:GetModule("Database"):GetSetting("reminderGlowStyle")
    or "pixel"
  if frame._cdbGlow == style then
    return
  end
  stopGlow(frame)
  if style == "button" then
    LCG.ButtonGlow_Start(frame) -- Blizzard default (untinted IconAlert)
  elseif style == "autocast" then
    LCG.AutoCastGlow_Start(frame, PIXEL_GLOW_COLOR, 8, 0.25, 1, 0, 0)
  elseif style == "proc" then
    -- Full start flash is sized for action buttons; skip it on timeline icons.
    LCG.ProcGlow_Start(frame, {
      startAnim = frame._cdbGlowSize ~= "small",
    })
  else
    local thickness = frame._cdbGlowSize == "small" and 1 or 2
    LCG.PixelGlow_Start(frame, PIXEL_GLOW_COLOR, 8, 0.25, nil, thickness, 0, 0, true)
  end
  frame._cdbGlow = style
end

local function setGlow(frame, enabled, styleOverride)
  if enabled then
    startGlow(frame, styleOverride)
  elseif frame._cdbGlow then
    stopGlow(frame)
  end
end

local function createCountdown(parent, size)
  local text = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  local path, _, flags = text:GetFont()
  if path then
    text:SetFont(path, size or 16, "OUTLINE")
  end
  text:SetTextColor(1, 1, 1, 1)
  text:SetShadowColor(0, 0, 0, 1)
  text:SetShadowOffset(1, -1)
  return text
end

function hud:BuildTimeline()
  local frame = CreateFrame("Frame", "CooldownBriefTimeline", UIParent, "BackdropTemplate")
  frame:SetSize(TIMELINE_W, TIMELINE_H)
  if frame.SetBackdrop then
    frame:SetBackdrop({
      bgFile = WHITE8X8,
      edgeFile = WHITE8X8,
      edgeSize = 1,
      insets = { left = 0, right = 0, top = 0, bottom = 0 },
    })
  end
  -- ECP: dark rail holds boss icons (left of line) and assigned CDs (right of
  -- line). Ability labels hang outside to the left.
  frame:SetBackdropColor(0.02, 0.02, 0.03, 0.84)
  frame:SetBackdropBorderColor(0.62, 0.38, 0.82, 0.9)
  applyPosition(frame, "hud", { point = "RIGHT", relativePoint = "RIGHT", x = -60, y = 40 })

  local handle = CreateFrame("Frame", nil, frame, "BackdropTemplate")
  handle:SetSize(58, 15)
  handle:SetPoint("BOTTOM", frame, "TOP", 0, 1)
  if handle.SetBackdrop then
    handle:SetBackdrop({
      bgFile = WHITE8X8,
      edgeFile = WHITE8X8,
      edgeSize = 1,
    })
  end
  handle:SetBackdropColor(0.08, 0.08, 0.1, 0.9)
  handle:SetBackdropBorderColor(0.62, 0.38, 0.82, 0.85)
  handle.label = handle:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  handle.label:SetPoint("CENTER", 0, 0)
  handle.label:SetText("refresh")
  handle.label:SetTextColor(1, 0.9, 0.3, 1)
  handle:Hide()
  frame.handle = handle
  makeMovable(frame, "hud", handle)

  local rail = frame:CreateTexture(nil, "ARTWORK")
  rail:SetColorTexture(0.92, 0.92, 0.95, 0.9)
  rail:SetWidth(2)
  local defaultRailX = timelineRailX(TIMELINE_W)
  rail:SetPoint("TOPLEFT", frame, "TOPLEFT", defaultRailX, -8)
  rail:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", defaultRailX, 8)
  frame.rail = rail
  frame.railX = defaultRailX

  frame.rows = {}
  for index = 1, MAX_EVENTS do
    local row = CreateFrame("Frame", nil, frame)
    row:SetSize(TIMELINE_W, BOSS_ICON)
    row:Hide()

    row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.label:SetWidth(LABEL_W)
    row.label:SetJustifyH("RIGHT")
    row.label:SetWordWrap(false)
    row.label:SetTextColor(0.95, 0.95, 0.98, 1)
    setFontSize(row.label, 11, "")

    row.bossIcon = createIcon(row, BOSS_ICON)
    row.bossCd = createCountdown(row, 14)
    row.bossCd:SetPoint("CENTER", row.bossIcon, 0, 0)

    row.cds = {}
    for cdIndex = 1, MAX_CDS do
      local cd = CreateFrame("Frame", nil, row)
      cd:SetSize(CD_ICON, CD_ICON)
      cd._cdbGlowSize = "small"

      cd.icon = createIcon(cd, CD_ICON)
      cd.icon:SetAllPoints()
      cd.cd = createCountdown(cd, 12)
      cd.cd:SetPoint("CENTER", cd.icon, 0, 0)
      cd.name = cd:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
      cd.name:SetPoint("TOP", cd.icon, "BOTTOM", 0, 0)
      setFontSize(cd.name, 8, "")
      cd.name:Hide()
      cd:Hide()
      row.cds[cdIndex] = cd
    end

    layoutTimelineRow(row, defaultRailX, BOSS_ICON, CD_ICON, LABEL_W)
    frame.rows[index] = row
  end

  makeResizable(frame, {
    uniform = true,
    baseWidth = TIMELINE_W,
    baseHeight = TIMELINE_H,
    minScale = SCALE_MIN,
    maxScale = SCALE_MAX,
    onResize = function(scale)
      hud:ApplyTimelineScale(scale, false)
    end,
    onResizeEnd = function(scale)
      hud:ApplyTimelineScale(scale, true)
    end,
  })

  return frame
end

function hud:BuildReminders()
  local frame = CreateFrame("Frame", "CooldownBriefReminders", UIParent)
  frame:SetSize(REMINDER_SIZE * 4 + 24, REMINDER_SIZE + 28)
  applyPosition(frame, "reminders", { point = "CENTER", relativePoint = "CENTER", x = 0, y = 120 })

  local handle = CreateFrame("Frame", nil, frame, "BackdropTemplate")
  handle:SetSize(56, 16)
  handle:SetPoint("BOTTOM", frame, "TOP", 0, 2)
  theme():SetBackdrop(handle, "bgButton", "borderMuted")
  handle.label = handle:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  handle.label:SetPoint("CENTER")
  handle.label:SetText("move")
  handle.label:SetTextColor(1, 0.9, 0.3, 1)
  handle:Hide()
  frame.handle = handle
  makeMovable(frame, "reminders", handle)

  frame.icons = {}
  for index = 1, 4 do
    local slot = CreateFrame("Frame", nil, frame)
    slot:SetSize(REMINDER_SIZE, REMINDER_SIZE + 4)
    slot:SetPoint("LEFT", 8 + (index - 1) * (REMINDER_SIZE + 8), 0)
    slot.icon = createIcon(slot, REMINDER_SIZE)
    slot.icon:SetPoint("TOP", 0, 0)
    slot.cd = createCountdown(slot, 22)
    slot.cd:SetPoint("CENTER", slot.icon, 0, 0)
    slot:Hide()
    frame.icons[index] = slot
  end

  makeResizable(frame, {
    uniform = true,
    baseWidth = REMINDER_SIZE * 2 + 24,
    baseHeight = REMINDER_SIZE + 8,
    minScale = SCALE_MIN,
    maxScale = SCALE_MAX,
    onResize = function(scale)
      hud:ApplyReminderScale(scale, false)
    end,
    onResizeEnd = function(scale)
      hud:ApplyReminderScale(scale, true)
    end,
  })

  return frame
end

function hud:Initialize()
  if type(CreateFrame) ~= "function" then
    return false
  end
  self.preview = false
  self.unlocked = false
  self.timeline = self:BuildTimeline()
  self.reminders = self:BuildReminders()
  self.frame = self.timeline -- legacy alias
  self:MigrateLegacyScale()
  self:ApplySavedSizes()
  self.timeline:Hide()
  self.reminders:Hide()
  return true
end

--- Convert the old global hudScale into independent pixel sizes once.
function hud:MigrateLegacyScale()
  local db = CDB:GetModule("Database")
  local scale = tonumber(db:GetSetting("hudScale"))
  if not scale or math.abs(scale - 1) < 0.001 then
    return
  end
  local ui = db.data and db.data.ui
  if not ui then
    return
  end
  ui.hud = ui.hud or {}
  ui.reminders = ui.reminders or {}
  if not ui.hud.width or not ui.hud.height then
    ui.hud.width = TIMELINE_W * scale
    ui.hud.height = TIMELINE_H * scale
  end
  if not ui.reminders.iconSize then
    ui.reminders.iconSize = REMINDER_SIZE * scale
  end
  db:SetSetting("hudScale", 1)
end

function hud:ApplySavedSizes()
  local ui = CDB:GetModule("Database"):GetUISettings() or {}
  local hudUi = ui.hud or {}
  local remUi = ui.reminders or {}

  local timelineScale = 1
  if type(hudUi.scale) == "number" then
    timelineScale = hudUi.scale
  elseif type(hudUi.height) == "number" then
    timelineScale = hudUi.height / TIMELINE_H
  elseif type(hudUi.width) == "number" then
    timelineScale = hudUi.width / TIMELINE_W
  end
  self:ApplyTimelineScale(timelineScale, false)

  local reminderScale = 1
  if type(remUi.scale) == "number" then
    reminderScale = remUi.scale
  elseif type(remUi.iconSize) == "number" then
    reminderScale = remUi.iconSize / REMINDER_SIZE
  end
  self:ApplyReminderScale(reminderScale, false)

  if self.timeline then
    self.timeline:SetScale(1)
  end
  if self.reminders then
    self.reminders:SetScale(1)
  end
end

--- Uniform scale for the rail + icons. Labels stay outside and scale with it.
function hud:ApplyTimelineScale(scale, persist)
  scale = clamp(tonumber(scale) or 1, SCALE_MIN, SCALE_MAX)
  scale = math.floor(scale * 100 + 0.5) / 100

  local width = TIMELINE_W * scale
  local height = TIMELINE_H * scale
  local boss = math.max(12, math.floor(BOSS_ICON * scale + 0.5))
  local cd = math.max(10, math.floor(CD_ICON * scale + 0.5))
  local pad = math.max(8, math.floor(TIMELINE_PAD * scale + 0.5))
  local labelW = math.max(48, math.floor(LABEL_W * scale + 0.5))
  local fontBoss = math.max(9, math.floor(14 * scale + 0.5))
  local fontCd = math.max(8, math.floor(12 * scale + 0.5))
  local fontLabel = math.max(8, math.floor(11 * scale + 0.5))
  local railX = timelineRailX(width)

  local frame = self.timeline
  if not frame then
    return scale
  end
  frame:SetSize(width, height)
  frame.layout = {
    scale = scale,
    width = width,
    height = height,
    boss = boss,
    cd = cd,
    pad = pad,
    labelW = labelW,
    railX = railX,
  }
  frame.railX = railX
  if frame.rail then
    frame.rail:ClearAllPoints()
    frame.rail:SetWidth(math.max(1, math.floor(2 * scale + 0.5)))
    frame.rail:SetPoint("TOPLEFT", frame, "TOPLEFT", railX, -math.max(4, 8 * scale))
    frame.rail:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", railX, math.max(4, 8 * scale))
  end

  for _, row in ipairs(frame.rows or {}) do
    row:SetHeight(boss)
    setFontSize(row.label, fontLabel, "")
    setFontSize(row.bossCd, fontBoss, "OUTLINE")
    layoutTimelineRow(row, railX, boss, cd, labelW)
    for _, cdFrame in ipairs(row.cds) do
      setFontSize(cdFrame.cd, fontCd, "OUTLINE")
    end
  end

  if persist then
    CDB:GetModule("Database"):SetUISize("hud", {
      width = width,
      height = height,
      scale = scale,
    })
  end

  if self._lastTimelineEvents then
    self:RenderTimeline(self._lastTimelineEvents)
  end
  return scale
end

function hud:ApplyReminderScale(scale, persist)
  scale = clamp(tonumber(scale) or 1, SCALE_MIN, SCALE_MAX)
  scale = math.floor(scale * 100 + 0.5) / 100
  local iconSize = math.max(24, math.floor(REMINDER_SIZE * scale + 0.5))
  local frame = self.reminders
  if not frame then
    return scale
  end
  frame.iconSize = iconSize
  frame.scale = scale
  local fontSize = math.max(12, math.floor(22 * scale + 0.5))
  frame:SetHeight(iconSize + 8)
  for index, slot in ipairs(frame.icons or {}) do
    slot:SetSize(iconSize, iconSize + 4)
    slot:ClearAllPoints()
    slot:SetPoint("LEFT", 8 + (index - 1) * (iconSize + 8), 0)
    slot.icon:SetSize(iconSize, iconSize)
    setFontSize(slot.cd, fontSize, "OUTLINE")
  end
  local count = frame._visibleCount or 1
  frame:SetWidth(math.max(iconSize + 16, 16 + count * (iconSize + 8)))

  if persist then
    CDB:GetModule("Database"):SetUISize("reminders", {
      iconSize = iconSize,
      scale = scale,
    })
  end
  return scale
end

function hud:ApplyTimelineSize(width, height, persist)
  return self:ApplyTimelineScale((tonumber(height) or TIMELINE_H) / TIMELINE_H, persist)
end

function hud:ApplyReminderSize(iconSize, persist)
  return self:ApplyReminderScale((tonumber(iconSize) or REMINDER_SIZE) / REMINDER_SIZE, persist)
end

function hud:GetScale()
  local frame = self.timeline
  if frame and frame.layout and frame.layout.scale then
    return frame.layout.scale
  end
  return 1
end

function hud:SetScale(scale)
  scale = self:ApplyTimelineScale(scale, true)
  if self.preview then
    self:EnterPreview()
  end
  return scale
end

function hud:ApplyScale()
  self:ApplySavedSizes()
end

function hud:SetUnlocked(on)
  self.unlocked = on and true or false
  if self.timeline and self.timeline.handle then
    self.timeline.handle:SetShown(self.unlocked)
  end
  if self.timeline and self.timeline.resizeGrip then
    self.timeline.resizeGrip:SetShown(self.unlocked)
  end
  if self.reminders and self.reminders.handle then
    self.reminders.handle:SetShown(self.unlocked)
  end
  if self.reminders and self.reminders.resizeGrip then
    self.reminders.resizeGrip:SetShown(self.unlocked)
  end
end

function hud:ShouldShowTimeline()
  local db = CDB:GetModule("Database")
  return db:GetSetting("hudVisible") and db:GetSetting("timelineMode")
end

function hud:ShouldShowReminders()
  local db = CDB:GetModule("Database")
  return db:GetSetting("hudVisible") and db:GetSetting("remindersEnabled")
end

function hud:Show()
  if self:ShouldShowTimeline() and self.timeline then
    self.timeline:Show()
  end
  if self:ShouldShowReminders() and self.reminders then
    -- reminders only appear when there is content (Update decides)
    self.reminders:Show()
  end
end

function hud:Hide()
  if self.preview then
    return
  end
  if self.timeline then
    self.timeline:Hide()
  end
  if self.reminders then
    self.reminders:Hide()
  end
end

function hud:Toggle()
  local db = CDB:GetModule("Database")
  local visible = not db:GetSetting("hudVisible")
  db:SetSetting("hudVisible", visible)
  if visible then
    self:Show()
  else
    self.preview = false
    self:SetUnlocked(false)
    if self.timeline then
      self.timeline:Hide()
    end
    if self.reminders then
      self.reminders:Hide()
    end
  end
end

function hud:EnterPreview()
  self.preview = true
  self:SetUnlocked(true)
  local icons = CDB:GetModule("UI.Icons")
  local readiness = CDB:GetModule("Planner.Readiness")
  local function spell(token)
    local cd = readiness:GetCooldown(token)
    return cd and cd.spellID or icons.FALLBACK
  end

  self:Update({
    events = {
      {
        eta = 28,
        label = "Unleashing Void",
        spellID = 1263297,
        assignments = {
          { token = "darkness", spellID = spell("darkness"), mine = true, name = "You", class = "DEMONHUNTER" },
          { token = "barrier", spellID = spell("barrier"), mine = false, name = "Disc", class = "PRIEST" },
        },
      },
      {
        eta = 25,
        label = "AOE",
        spellID = 1263523,
        assignments = {
          { token = "barrier", spellID = spell("barrier"), mine = false, name = "Disc", class = "PRIEST" },
        },
      },
      {
        eta = 19,
        label = "Void Slash",
        spellID = 1263440,
        assignments = {},
      },
      {
        eta = 10,
        label = "Decimate",
        spellID = 1263282,
        assignments = {
          { token = "fortifying_brew", spellID = spell("fortifying_brew"), mine = true, name = "You", class = "MONK" },
          { token = "obsidian_scales", spellID = spell("obsidian_scales"), mine = false, name = "Evoker", class = "EVOKER" },
        },
      },
    },
    reminders = {
      {
        eta = 4,
        token = "ironbark",
        spellID = spell("ironbark"),
        label = "Ironbark",
      },
      {
        eta = 4,
        token = "tranquility",
        spellID = spell("tranquility"),
        label = "Tranquility",
      },
    },
  })

  self.timeline:Show()
  self.reminders:Show()
  CDB:Print("HUD preview on — drag handles to move, yellow corners to resize. /cdb preview again to close.")
end

function hud:ExitPreview()
  self.preview = false
  self:SetUnlocked(false)
  local runtime = CDB:GetModule("Runtime.Controller")
  if runtime and runtime.active then
    runtime:Refresh()
  else
    self:Update({ events = {}, reminders = {}, message = "Clear" })
    self.timeline:Hide()
    self.reminders:Hide()
  end
  CDB:Print("HUD preview off.")
end

function hud:TogglePreview()
  if self.preview then
    self:ExitPreview()
  else
    self:EnterPreview()
  end
end

--- Counts down a fake reminder so the frame can be verified out of combat.
function hud:DemoReminders(seconds)
  local db = CDB:GetModule("Database")
  if not db:GetSetting("hudVisible") then
    db:SetSetting("hudVisible", true)
  end
  if not db:GetSetting("remindersEnabled") then
    db:SetSetting("remindersEnabled", true)
  end

  local readiness = CDB:GetModule("Planner.Readiness")
  local function spellFor(token)
    local cd = readiness:GetCooldown(token)
    return cd and cd.spellID
  end

  local total = seconds or 5
  local startedAt = GetTime and GetTime() or 0
  self.demoUntil = startedAt + total

  if not self.demoTicker and type(CreateFrame) == "function" then
    self.demoTicker = CreateFrame("Frame")
  end
  if not self.demoTicker then
    return
  end

  self.demoTicker:SetScript("OnUpdate", function()
    local now = GetTime and GetTime() or 0
    local remaining = (self.demoUntil or 0) - now
    if remaining <= -1 then
      self.demoTicker:SetScript("OnUpdate", nil)
      self:RenderReminders({})
      if not (CDB:GetModule("Runtime.Controller").active or self.preview) then
        self.reminders:Hide()
      end
      return
    end
    self:RenderReminders({
      {
        eta = math.max(0, remaining),
        token = "revival",
        spellID = spellFor("revival"),
        label = "Revival",
      },
    })
  end)

  self.reminders:Show()
  CDB:Print(string.format("Reminder demo for %ds.", total))
end

function hud:RenderTimeline(events)
  local frame = self.timeline
  if not frame then
    return
  end
  if not self.preview and not self:ShouldShowTimeline() then
    frame:Hide()
    return
  end

  events = events or {}
  self._lastTimelineEvents = events
  local visible = {}
  for _, event in ipairs(events) do
    local eta = event.eta or 0
    if eta >= -0.5 and eta <= TIMELINE_WINDOW then
      visible[#visible + 1] = event
      if #visible >= MAX_EVENTS then
        break
      end
    end
  end
  local count = #visible

  for _, row in ipairs(frame.rows) do
    row:Hide()
  end

  local layout = frame.layout or {
    width = TIMELINE_W,
    height = TIMELINE_H,
    boss = BOSS_ICON,
    cd = CD_ICON,
    pad = TIMELINE_PAD,
    labelW = LABEL_W,
    scale = 1,
  }
  local height = layout.height
  local width = layout.width
  local boss = layout.boss
  local cd = layout.cd
  local labelW = layout.labelW or LABEL_W
  local scale = layout.scale or 1
  local edgePad = math.max(4, 8 * scale)

  -- Keep uniform rail width; multiple CDs stack vertically (one column).
  local singleCol = boss + 4 + 2 + 4 + cd + 4
  if singleCol > width then
    width = singleCol
  end
  local railX = timelineRailX(width)
  frame:SetWidth(width)
  frame:SetHeight(height)
  frame.railX = railX
  if frame.rail then
    frame.rail:ClearAllPoints()
    frame.rail:SetWidth(math.max(1, math.floor(2 * scale + 0.5)))
    frame.rail:SetPoint("TOPLEFT", frame, "TOPLEFT", railX, -edgePad)
    frame.rail:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", railX, edgePad)
  end

  -- Per-event stack heights drive vertical spacing so stacked CDs don't overlap.
  local rowHeights = {}
  for index = 1, count do
    local n = math.min(#(visible[index].assignments or {}), MAX_CDS)
    rowHeights[index] = math.max(boss, stackHeight(cd, math.max(1, n)))
  end

  local function rowBounds(index)
    local half = rowHeights[index] / 2
    local lo = half + edgePad
    local hi = height - half - edgePad
    if hi < lo then
      return height / 2, height / 2
    end
    return lo, hi
  end

  -- Ideal time→Y positions, clamped so the full CD stack stays inside the rail.
  local positions = {}
  local globalLo = boss / 2 + edgePad
  local globalHi = height - boss / 2 - edgePad
  local span = math.max(1, globalHi - globalLo)
  for index = 1, count do
    local lo, hi = rowBounds(index)
    local rawEta = math.max(0, math.min(TIMELINE_WINDOW, visible[index].eta or 0))
    local ideal = globalLo + (rawEta / TIMELINE_WINDOW) * span
    positions[index] = clamp(ideal, lo, hi)
  end
  for index = 2, count do
    local gap = (rowHeights[index - 1] + rowHeights[index]) / 2 + 2
    if positions[index] < positions[index - 1] + gap then
      positions[index] = positions[index - 1] + gap
    end
  end
  -- If the stack ran past the top, shift everything down.
  if count > 0 then
    local _, topHi = rowBounds(count)
    if positions[count] > topHi then
      local overflow = positions[count] - topHi
      for index = 1, count do
        positions[index] = positions[index] - overflow
      end
    end
  end
  -- Still too tall for the rail: compress into each row's legal band.
  if count > 1 then
    local lo1 = rowBounds(1)
    local _, hiN = rowBounds(count)
    if positions[1] < lo1 or positions[count] > hiN then
      local from = positions[1]
      local to = positions[count]
      local oldSpan = to - from
      local avail = math.max(1, hiN - lo1)
      if oldSpan > 0 then
        for index = 1, count do
          local t = (positions[index] - from) / oldSpan
          local lo, hi = rowBounds(index)
          positions[index] = clamp(lo1 + t * avail, lo, hi)
        end
      end
    end
  end
  for index = 1, count do
    local lo, hi = rowBounds(index)
    positions[index] = clamp(positions[index], lo, hi)
  end

  for index = 1, count do
    local event = visible[index]
    local row = frame.rows[index]
    local assignmentCount = math.min(#(event.assignments or {}), MAX_CDS)
    row:SetWidth(width)
    layoutTimelineRow(row, railX, boss, cd, labelW, math.max(1, assignmentCount))

    row:ClearAllPoints()
    row:SetPoint("CENTER", frame, "BOTTOM", 0, positions[index])

    local label = event.label or event.name or ""
    -- Prefer short labels; fall back to trimmed ability name.
    if #label > 12 then
      label = label:sub(1, 11) .. "…"
    end
    row.label:SetText(label)
    row.bossIcon:SetTexture(CDB:GetModule("UI.Icons"):GetSpellIcon(event.spellID))
    local eta = math.max(0, math.floor((event.eta or 0) + 0.5))
    row.bossCd:SetText(tostring(eta))

    for _, cdFrame in ipairs(row.cds) do
      cdFrame._cdbUsed = false
    end

    -- Show every planner assignment; your own CDs first, with glow.
    local showParty = CDB:GetModule("Database"):GetSetting("partyStrip")
    local assignments = {}
    for _, assignment in ipairs(event.assignments or {}) do
      if assignment.mine then
        table.insert(assignments, 1, assignment)
      else
        assignments[#assignments + 1] = assignment
      end
    end

    for cdIndex = 1, math.min(#assignments, MAX_CDS) do
      local assignment = assignments[cdIndex]
      local cdFrame = row.cds[cdIndex]
      cdFrame._cdbUsed = true
      cdFrame.icon:SetTexture(
        CDB:GetModule("UI.Icons"):GetAssignmentIcon(assignment.token, assignment.spellID)
      )
      cdFrame.cd:SetText(tostring(eta))
      -- Proc bloom is sized for big action buttons; use pixel on the rail.
      local glowStyle = CDB:GetModule("Database"):GetSetting("reminderGlowStyle") or "pixel"
      if glowStyle == "proc" then
        glowStyle = "pixel"
      end
      setGlow(cdFrame, assignment.mine and true or false, glowStyle)
      if showParty and assignment.name and not assignment.mine then
        local name = assignment.name
        if #name > 6 then
          name = name:sub(1, 5) .. "…"
        end
        cdFrame.name:SetText(name)
        cdFrame.name:SetTextColor(classRGB(assignment.class))
        cdFrame.name:Show()
      else
        cdFrame.name:SetText("")
        cdFrame.name:Hide()
      end
      cdFrame:Show()
    end
    for _, cdFrame in ipairs(row.cds) do
      if not cdFrame._cdbUsed then
        setGlow(cdFrame, false)
        cdFrame:Hide()
      end
    end
    row:Show()
  end

  if self.preview or count > 0 or (CDB:GetModule("Runtime.Controller").active) then
    frame:Show()
  else
    frame:Hide()
  end
end

function hud:RenderReminders(reminders)
  local frame = self.reminders
  if not frame then
    return
  end
  if not self.preview and not self:ShouldShowReminders() then
    frame:Hide()
    return
  end

  reminders = reminders or {}
  local glowOn = CDB:GetModule("Database"):GetSetting("reminderGlow") and true or false
  local count = math.min(#reminders, #frame.icons)

  for index, slot in ipairs(frame.icons) do
    slot._cdbUsed = false
  end

  if count == 0 and not self.preview then
    for _, slot in ipairs(frame.icons) do
      setGlow(slot, false)
      slot:Hide()
    end
    frame:Hide()
    return
  end

  local iconSize = frame.iconSize or REMINDER_SIZE
  frame._visibleCount = math.max(1, count)
  frame:SetWidth(math.max(iconSize + 16, 16 + count * (iconSize + 8)))
  frame:SetHeight(iconSize + 8)
  for index = 1, count do
    local reminder = reminders[index]
    local slot = frame.icons[index]
    slot._cdbUsed = true
    slot:ClearAllPoints()
    slot:SetPoint("LEFT", 8 + (index - 1) * (iconSize + 8), 0)
    slot.icon:SetTexture(
      CDB:GetModule("UI.Icons"):GetAssignmentIcon(reminder.token, reminder.spellID)
    )
    local eta = math.max(0, math.floor((reminder.eta or 0) + 0.5))
    slot.cd:SetText(eta > 0 and (eta .. "s") or "NOW")
    setGlow(slot, glowOn)
    slot:Show()
  end
  for _, slot in ipairs(frame.icons) do
    if not slot._cdbUsed then
      setGlow(slot, false)
      slot:Hide()
    end
  end

  if count > 0 or self.preview then
    frame:Show()
  end
end

function hud:Update(state)
  state = state or {}
  self:RenderTimeline(state.events)
  self:RenderReminders(state.reminders)
end
