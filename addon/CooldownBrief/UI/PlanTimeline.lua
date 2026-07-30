local _, CDB = ...

local timeline = CDB:RegisterModule("UI.PlanTimeline", {})

local FIGHT = 300
local LINE_Y = 200
local ICON = 28
local PAD_L = 28
local PAD_R = 28
local PLUS_SIZE = 24
local MARKER_MIN_GAP = ICON + 10
local PICKER_W = 300
local PICKER_ROW_H = 30

local function fmtTime(t)
  return CDB:GetModule("Util").FormatTime(t)
end

local function createMarker(parent)
  local components = CDB:GetModule("UI.Components")
  local mk = CreateFrame("Frame", nil, parent)
  mk:SetSize(ICON, ICON)
  mk:EnableMouse(true)

  mk.icon = mk:CreateTexture(nil, "ARTWORK")
  mk.icon:SetAllPoints()
  mk.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

  mk:SetScript("OnEnter", function(self)
    if not self.spellID then
      return
    end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetSpellByID(self.spellID)
    if self.occurrence and self.occurrence.label then
      GameTooltip:AddLine(self.occurrence.label, 0.7, 0.85, 1)
    end
    GameTooltip:Show()
  end)
  mk:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)

  mk.plus = components:PlusButton(mk, { size = PLUS_SIZE })
  mk.plus:SetPoint("BOTTOM", mk, "TOP", 0, 6)

  mk.time = mk:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  mk.time:SetPoint("TOP", mk, "BOTTOM", 0, -3)

  mk.label = mk:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  mk.label:SetPoint("TOP", mk.time, "BOTTOM", 0, -1)

  mk.defs = {}
  return mk
end

local function acquireDefButton(mk, index)
  local components = CDB:GetModule("UI.Components")
  local button = mk.defs[index]
  if button then
    return button
  end
  button = components:ImageButton(mk, { size = ICON, textSize = 9, textBanner = true })
  button:SetScript("OnEnter", function(self)
    if not self._token then
      return
    end
    local cd = CDB:GetModule("Planner.Readiness"):GetCooldown(self._token)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if cd and cd.spellID then
      GameTooltip:SetSpellByID(cd.spellID)
    else
      GameTooltip:SetText(self._token)
    end
    GameTooltip:AddLine("Right-click to remove", 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  mk.defs[index] = button
  return button
end

function timeline:Initialize(parent)
  if self.frame or type(CreateFrame) ~= "function" then
    return self.frame ~= nil
  end

  local frame = CreateFrame("Frame", "CooldownBriefPlanTimeline", parent, "BackdropTemplate")
  if frame.SetBackdrop then
    frame:SetBackdrop({
      bgFile = "Interface\\Buttons\\WHITE8x8",
      edgeFile = "Interface\\Buttons\\WHITE8x8",
      edgeSize = 1,
    })
    frame:SetBackdropColor(0.04, 0.05, 0.07, 0.28)
    frame:SetBackdropBorderColor(0.2, 0.25, 0.32, 0.55)
  end

  frame.axis = frame:CreateTexture(nil, "ARTWORK")
  frame.axis:SetColorTexture(0.55, 0.6, 0.68, 0.85)
  frame.axis:SetHeight(2)
  frame.axis:SetPoint("TOPLEFT", PAD_L, -LINE_Y)
  frame.axis:SetPoint("TOPRIGHT", -PAD_R, -LINE_Y)

  frame.hint = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  frame.hint:SetPoint("TOPLEFT", 12, -10)
  frame.hint:SetText("Click + to assign a cooldown  ·  Right-click an assigned icon to remove")

  frame.ticks = {}
  frame.markers = {}

  frame:SetScript("OnSizeChanged", function()
    if self._boss then
      self:Render(self._boss)
    end
  end)

  self.frame = frame
  self:BuildPicker(parent)
  return true
end

function timeline:BuildPicker(parent)
  local picker = CreateFrame("Frame", "CooldownBriefCDPicker", parent, "BackdropTemplate")
  picker:SetSize(PICKER_W, 200)
  picker:SetFrameStrata("FULLSCREEN_DIALOG")
  if picker.SetBackdrop then
    local t = CDB:GetModule("UI.Theme")
    t:SetBackdrop(picker, "bg", "teal")
  end

  picker.title = picker:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  picker.title:SetPoint("TOPLEFT", 10, -8)
  picker.title:SetText("Assign cooldown")

  picker.close = CreateFrame("Button", nil, picker, "UIPanelCloseButton")
  picker.close:SetPoint("TOPRIGHT", 0, 0)
  picker.close:SetScript("OnClick", function()
    picker:Hide()
  end)

  local scroll = CreateFrame("ScrollFrame", nil, picker, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 8, -30)
  scroll:SetPoint("BOTTOMRIGHT", -28, 8)
  local content = CreateFrame("Frame", nil, scroll)
  content:SetSize(PICKER_W - 40, 20)
  scroll:SetScrollChild(content)
  picker.scroll = scroll
  picker.content = content
  picker.rows = {}
  picker:Hide()

  -- click-away catcher
  local catcher = CreateFrame("Button", "CooldownBriefCDPickerCatcher", parent)
  catcher:SetAllPoints(parent)
  catcher:SetFrameStrata("FULLSCREEN_DIALOG")
  catcher:SetFrameLevel(1)
  catcher:Hide()
  catcher:SetScript("OnClick", function()
    picker:Hide()
    catcher:Hide()
  end)
  picker:SetFrameLevel(10)

  picker:HookScript("OnHide", function()
    catcher:Hide()
  end)

  self.picker = picker
  self.catcher = catcher
end

function timeline:OpenPicker(anchor, occurrence)
  local picker = self.picker
  local variant = CDB:GetModule("Plans"):GetActive()
  if not picker or not variant or not occurrence then
    return
  end

  self._pickOccurrence = occurrence
  picker.title:SetText(string.format(
    "Assign @ %s — %s",
    fmtTime(occurrence.time),
    occurrence.label or occurrence.name or "?"
  ))

  local available = CDB:GetModule("Roster"):AvailableCooldowns(variant.rosterSlots)
  local icons = CDB:GetModule("UI.Icons")
  local readiness = CDB:GetModule("Planner.Readiness")

  for _, row in ipairs(picker.rows) do
    row:Hide()
  end

  local sections = {
    { key = "healer", title = "Healer CDs" },
    { key = "raid", title = "Raid CDs" },
    { key = "external", title = "Externals" },
    { key = "personal", title = "Personals" },
  }

  local y = -2
  local rowIndex = 0
  for _, section in ipairs(sections) do
    local any = false
    for _, cd in ipairs(available) do
      if cd.category == section.key then
        any = true
        break
      end
    end
    if any then
      rowIndex = rowIndex + 1
      local header = picker.rows[rowIndex]
      if not header or not header.isHeader then
        header = CreateFrame("Frame", nil, picker.content)
        header:SetSize(PICKER_W - 48, 18)
        header.isHeader = true
        header.text = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        header.text:SetPoint("LEFT", 4, 0)
        header.text:SetTextColor(0.7, 0.85, 1)
        picker.rows[rowIndex] = header
      end
      header.text:SetText(section.title)
      header:ClearAllPoints()
      header:SetPoint("TOPLEFT", 0, y)
      header:Show()
      y = y - 18

      for _, cd in ipairs(available) do
        if cd.category == section.key then
          rowIndex = rowIndex + 1
          local row = picker.rows[rowIndex]
          if not row or row.isHeader or not row.isCDRow then
            row = CreateFrame("Button", nil, picker.content, "BackdropTemplate")
            row:SetSize(PICKER_W - 48, PICKER_ROW_H - 4)
            row.isHeader = false
            row.isCDRow = true
            if row.SetBackdrop then
              row:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                edgeSize = 1,
              })
              row:SetBackdropColor(0.12, 0.14, 0.18, 0.95)
              row:SetBackdropBorderColor(0.25, 0.3, 0.38, 1)
            end
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(22, 22)
            row.icon:SetPoint("LEFT", 4, 0)
            row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.text:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
            row.text:SetPoint("RIGHT", -6, 0)
            row.text:SetJustifyH("LEFT")
            row:SetHighlightTexture("Interface\\Buttons\\WHITE8x8", "ADD")
            local hl = row:GetHighlightTexture()
            if hl then
              hl:SetVertexColor(1, 1, 1, 0.1)
            end
            picker.rows[rowIndex] = row
          end

          local slot = CDB:GetModule("Roster"):FindSlotForCooldown(variant.rosterSlots, cd.token)
          local ready = readiness:IsReady(
            variant.assignments,
            occurrence.id,
            cd.token,
            slot and slot.id,
            occurrence.defTime
          )
          row.icon:SetTexture(icons:GetSpellIcon(cd.spellID))
          row.icon:SetDesaturated(not ready)
          row.icon:SetAlpha(ready and 1 or 0.45)
          row.text:SetText(string.format(
            "%s%s  ·  %ss",
            cd.name,
            ready and "" or " (not ready)",
            tostring(cd.cooldown)
          ))
          row:SetScript("OnClick", function()
            if not ready then
              CDB:Print((cd.short or cd.name) .. " is still on cooldown at this time.")
              return
            end
            local assignment, err = CDB:GetModule("Plans"):Assign(
              occurrence,
              cd.token,
              slot and slot.id
            )
            if not assignment then
              CDB:Print("Assign failed: " .. tostring(err))
              return
            end
            picker:Hide()
            self.catcher:Hide()
            self:Render(self._boss)
            local planner = CDB:GetModule("UI.PlannerFrame")
            if planner and planner.RefreshStatus then
              planner:RefreshStatus()
            end
          end)
          row:ClearAllPoints()
          row:SetPoint("TOPLEFT", 0, y)
          row:Show()
          y = y - PICKER_ROW_H
        end
      end
    end
  end

  picker.content:SetHeight(math.max(40, -y + 8))
  local height = math.min(420, math.max(120, -y + 48))
  picker:SetHeight(height)
  picker:ClearAllPoints()
  picker:SetPoint("TOP", anchor, "BOTTOM", 0, -8)
  local right = picker:GetRight()
  local parentRight = self.frame:GetParent() and self.frame:GetParent():GetRight()
  if right and parentRight and right > parentRight - 8 then
    picker:ClearAllPoints()
    picker:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -8)
  end
  self.catcher:Show()
  picker:Show()
end

function timeline:Render(boss)
  if not self.frame then
    return
  end
  self._boss = boss
  local frame = self.frame
  frame:Show()

  if not boss then
    for _, mk in ipairs(frame.markers) do
      mk:Hide()
    end
    return
  end

  local fightLength = (CDB.Data and CDB.Data.fightLength) or FIGHT
  local width = frame:GetWidth()
  if not width or width < 50 then
    width = 700
  end
  local axisW = width - PAD_L - PAD_R
  local function xAt(t)
    return PAD_L + (math.min(t, fightLength) / fightLength) * axisW
  end

  local maxMinute = math.floor(fightLength / 60)
  for m = 0, maxMinute do
    local tick = frame.ticks[m]
    if not tick then
      tick = {}
      tick.line = frame:CreateTexture(nil, "ARTWORK")
      tick.line:SetColorTexture(0.55, 0.6, 0.68, 0.85)
      tick.line:SetSize(1, 8)
      tick.label = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
      frame.ticks[m] = tick
    end
    local x = xAt(m * 60)
    tick.line:ClearAllPoints()
    tick.line:SetPoint("CENTER", frame, "TOPLEFT", x, -LINE_Y)
    tick.label:ClearAllPoints()
    tick.label:SetPoint("TOP", frame, "TOPLEFT", x, -LINE_Y - 10)
    tick.label:SetText(fmtTime(m * 60))
    tick.line:Show()
    tick.label:Show()
  end

  local occModule = CDB:GetModule("Planner.Occurrences")
  local icons = CDB:GetModule("UI.Icons")
  local list = occModule:GenerateForBoss(boss, fightLength)
  local assignments = CDB:GetModule("Plans"):AssignmentsForBoss(boss.id)
  local byOcc = {}
  for _, assignment in ipairs(assignments) do
    byOcc[assignment.occurrenceId] = byOcc[assignment.occurrenceId] or {}
    local bucket = byOcc[assignment.occurrenceId]
    bucket[#bucket + 1] = assignment
  end

  for _, mk in ipairs(frame.markers) do
    mk:Hide()
  end

  local prevX
  for index, occurrence in ipairs(list) do
    local mk = frame.markers[index]
    if not mk then
      mk = createMarker(frame)
      frame.markers[index] = mk
    end
    mk:Show()
    mk.spellID = occurrence.spellID
    mk.occurrence = occurrence
    mk.icon:SetTexture(icons:GetSpellIcon(occurrence.spellID))
    mk.time:SetText(fmtTime(occurrence.time))
    mk.label:SetText(occurrence.label or "")

    local x = xAt(occurrence.time)
    if prevX and x < prevX + MARKER_MIN_GAP then
      x = prevX + MARKER_MIN_GAP
    end
    prevX = x

    mk:ClearAllPoints()
    mk:SetPoint("CENTER", frame, "TOPLEFT", x, -LINE_Y)

    local down = (index % 2 == 0)
    mk.plus:ClearAllPoints()
    mk.time:ClearAllPoints()
    mk.label:ClearAllPoints()
    if down then
      mk.plus:SetPoint("TOP", mk, "BOTTOM", 0, -6)
      mk.time:SetPoint("BOTTOM", mk, "TOP", 0, 3)
      mk.label:SetPoint("BOTTOM", mk.time, "TOP", 0, 1)
    else
      mk.plus:SetPoint("BOTTOM", mk, "TOP", 0, 6)
      mk.time:SetPoint("TOP", mk, "BOTTOM", 0, -3)
      mk.label:SetPoint("TOP", mk.time, "BOTTOM", 0, -1)
    end

    mk.plus:SetOnClick(function(btn)
      self:OpenPicker(btn, occurrence)
    end)

    for _, defBtn in ipairs(mk.defs) do
      defBtn:Hide()
    end

    local assigned = byOcc[occurrence.id] or {}
    local prev = mk.plus
    for di, assignment in ipairs(assigned) do
      local defBtn = acquireDefButton(mk, di)
      local cd = CDB:GetModule("Planner.Readiness"):GetCooldown(assignment.token)
      defBtn._token = assignment.token
      defBtn:SetImage(icons:GetCooldownIcon(assignment.token))
      defBtn:SetText(cd and cd.short or assignment.token)
      defBtn:SetOnClick(function(_, mouseButton)
        if mouseButton == "RightButton" then
          CDB:GetModule("Plans"):Unassign(occurrence.id, assignment.token)
          self:Render(boss)
          local planner = CDB:GetModule("UI.PlannerFrame")
          if planner and planner.RefreshStatus then
            planner:RefreshStatus()
          end
        end
      end)
      defBtn:ClearAllPoints()
      if down then
        defBtn:SetPoint("TOP", prev, "BOTTOM", 0, -4)
      else
        defBtn:SetPoint("BOTTOM", prev, "TOP", 0, 4)
      end
      defBtn:Show()
      prev = defBtn
    end
  end
end

function timeline:Hide()
  if self.frame then
    self.frame:Hide()
  end
  if self.picker then
    self.picker:Hide()
  end
  if self.catcher then
    self.catcher:Hide()
  end
end
