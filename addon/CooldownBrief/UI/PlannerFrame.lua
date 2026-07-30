local _, CDB = ...

local planner = CDB:RegisterModule("UI.PlannerFrame", {})

local function theme()
  return CDB:GetModule("UI.Theme")
end

local function components()
  return CDB:GetModule("UI.Components")
end

local function makeButton(parent, text, width, onClick, primary)
  return components():TextButton(parent, {
    text = text,
    width = width or 90,
    height = 24,
    primary = primary,
    onClick = onClick,
  })
end

local function classIconCoords(classFile)
  if CLASS_ICON_TCOORDS and classFile and CLASS_ICON_TCOORDS[classFile] then
    return unpack(CLASS_ICON_TCOORDS[classFile])
  end
  return 0.25, 0.5, 0, 0.25
end

function planner:BuildClassDropdown()
  if self.classMenu then
    return self.classMenu
  end

  -- Parented to the planner so Escape/close can never strand the click-catcher.
  local owner = self.frame or UIParent
  local menu = CreateFrame("Frame", "CooldownBriefClassMenu", owner, "BackdropTemplate")
  menu:SetSize(180, 280)
  menu:SetFrameStrata("FULLSCREEN_DIALOG")
  theme():SetBackdrop(menu, "bg", "teal")
  menu:Hide()
  menu.rows = {}

  local catcher = CreateFrame("Button", "CooldownBriefClassMenuCatcher", owner)
  catcher:SetAllPoints(UIParent)
  catcher:SetFrameStrata("FULLSCREEN_DIALOG")
  catcher:SetFrameLevel(1)
  catcher:RegisterForClicks("AnyUp")
  catcher:Hide()
  catcher:SetScript("OnClick", function()
    menu:Hide()
    catcher:Hide()
  end)
  menu:SetFrameLevel(10)
  menu:HookScript("OnHide", function()
    catcher:Hide()
  end)

  self.classMenu = menu
  self.classMenuCatcher = catcher
  return menu
end

function planner:OpenClassDropdown(slotIndex, anchor)
  local roster = CDB:GetModule("Roster")
  local menu = self:BuildClassDropdown()
  local catcher = self.classMenuCatcher
  local icons = CDB:GetModule("UI.Icons")

  for _, row in ipairs(menu.rows) do
    row:Hide()
  end

  local y = -6
  local rowIndex = 0
  local function addRow(label, classFile, desaturate)
    rowIndex = rowIndex + 1
    local row = menu.rows[rowIndex]
    if not row then
      row = CreateFrame("Button", nil, menu, "BackdropTemplate")
      row:SetSize(168, 22)
      theme():SetBackdrop(row, "bgButton", "borderMuted")
      row.icon = row:CreateTexture(nil, "ARTWORK")
      row.icon:SetSize(18, 18)
      row.icon:SetPoint("LEFT", 4, 0)
      row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      row.text:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
      row.text:SetPoint("RIGHT", -4, 0)
      row.text:SetJustifyH("LEFT")
      row:SetHighlightTexture("Interface\\Buttons\\WHITE8x8", "ADD")
      local hl = row:GetHighlightTexture()
      if hl then
        hl:SetVertexColor(0.0, 0.94, 0.75, 0.12)
      end
      menu.rows[rowIndex] = row
    end
    if classFile then
      row.icon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
      row.icon:SetTexCoord(classIconCoords(classFile))
    else
      row.icon:SetTexture(icons.FALLBACK)
      row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    row.icon:SetDesaturated(desaturate and true or false)
    row.text:SetText(label)
    row:SetScript("OnClick", function()
      CDB:GetModule("Plans"):SetSlotClass(slotIndex, classFile)
      menu:Hide()
      catcher:Hide()
      self:Refresh()
    end)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 6, y)
    row:Show()
    y = y - 24
  end

  addRow("Clear", nil, true)
  for _, classFile in ipairs(roster.CLASSES) do
    addRow(roster:ClassLabel(classFile), classFile, false)
  end

  menu:SetHeight(math.max(40, -y + 10))
  menu:ClearAllPoints()
  menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
  catcher:Show()
  menu:Show()
end

function planner:BuildProfileDropdown()
  if self.profileMenu then
    return self.profileMenu
  end

  local owner = self.frame or UIParent
  local menu = CreateFrame("Frame", "CooldownBriefProfileMenu", owner, "BackdropTemplate")
  menu:SetSize(220, 120)
  menu:SetFrameStrata("FULLSCREEN_DIALOG")
  theme():SetBackdrop(menu, "bg", "teal")
  menu:Hide()
  menu.rows = {}

  local catcher = CreateFrame("Button", "CooldownBriefProfileMenuCatcher", owner)
  catcher:SetAllPoints(UIParent)
  catcher:SetFrameStrata("FULLSCREEN_DIALOG")
  catcher:SetFrameLevel(1)
  catcher:RegisterForClicks("AnyUp")
  catcher:Hide()
  catcher:SetScript("OnClick", function()
    menu:Hide()
    catcher:Hide()
  end)
  menu:SetFrameLevel(10)
  menu:HookScript("OnHide", function()
    catcher:Hide()
  end)

  self.profileMenu = menu
  self.profileMenuCatcher = catcher
  return menu
end

function planner:OpenProfileDropdown(anchor)
  local plans = CDB:GetModule("Plans")
  local active = plans:EnsureActive()
  local profiles = plans:ListProfiles(active.dungeonId)
  local menu = self:BuildProfileDropdown()
  local catcher = self.profileMenuCatcher

  for _, row in ipairs(menu.rows) do
    row:Hide()
  end

  local y = -6
  for index, profile in ipairs(profiles) do
    local row = menu.rows[index]
    if not row then
      row = CreateFrame("Button", nil, menu, "BackdropTemplate")
      row:SetSize(208, 22)
      theme():SetBackdrop(row, "bgButton", "borderMuted")
      row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      row.text:SetPoint("LEFT", 8, 0)
      row.text:SetPoint("RIGHT", -8, 0)
      row.text:SetJustifyH("LEFT")
      row:SetHighlightTexture("Interface\\Buttons\\WHITE8x8", "ADD")
      local hl = row:GetHighlightTexture()
      if hl then
        hl:SetVertexColor(0.0, 0.94, 0.75, 0.12)
      end
      menu.rows[index] = row
    end
    local selected = profile.id == active.id
    row.text:SetText(profile.name or "Profile")
    row.text:SetTextColor(theme():Unpack(selected and "teal" or "text"))
    row:SetScript("OnClick", function()
      plans:SelectProfile(profile.id)
      menu:Hide()
      catcher:Hide()
      self.selectedBossId = nil
      self:Refresh()
    end)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 6, y)
    row:Show()
    y = y - 24
  end

  menu:SetHeight(math.max(40, -y + 10))
  menu:ClearAllPoints()
  menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
  catcher:Show()
  menu:Show()
end

function planner:BuildNamePrompt()
  if self.namePrompt then
    return self.namePrompt
  end

  local prompt = CreateFrame("Frame", "CooldownBriefNamePrompt", self.frame or UIParent, "BackdropTemplate")
  prompt:SetSize(320, 110)
  prompt:SetPoint("CENTER")
  prompt:SetFrameStrata("FULLSCREEN_DIALOG")
  theme():SetBackdrop(prompt, "bg", "teal")
  prompt:Hide()
  prompt:EnableMouse(true)

  prompt.title = prompt:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  prompt.title:SetPoint("TOPLEFT", 14, -12)
  prompt.title:SetTextColor(theme():Unpack("teal"))
  prompt.title:SetText("Profile name")

  prompt.edit = CreateFrame("EditBox", nil, prompt, "BackdropTemplate")
  prompt.edit:SetSize(290, 24)
  prompt.edit:SetPoint("TOPLEFT", 14, -36)
  prompt.edit:SetAutoFocus(true)
  prompt.edit:SetFontObject(GameFontHighlight)
  prompt.edit:SetTextInsets(8, 8, 0, 0)
  theme():SetBackdrop(prompt.edit, "bgButton", "border")

  local btnOk = makeButton(prompt, "OK", 72, function()
    local text = prompt.edit:GetText()
    if prompt._onConfirm then
      prompt._onConfirm(text)
    end
    prompt:Hide()
  end, true)
  btnOk:SetPoint("BOTTOMRIGHT", -14, 12)

  local btnCancel = makeButton(prompt, "Cancel", 72, function()
    prompt:Hide()
  end)
  btnCancel:SetPoint("RIGHT", btnOk, "LEFT", -6, 0)

  prompt.edit:SetScript("OnEnterPressed", function()
    btnOk:Click()
  end)
  prompt.edit:SetScript("OnEscapePressed", function()
    prompt:Hide()
  end)

  self.namePrompt = prompt
  return prompt
end

function planner:PromptName(title, initial, onConfirm)
  local prompt = self:BuildNamePrompt()
  prompt.title:SetText(title or "Name")
  prompt.edit:SetText(initial or "")
  prompt.edit:HighlightText()
  prompt._onConfirm = onConfirm
  prompt:Show()
  prompt.edit:SetFocus()
end

function planner:CreateDungeonButton(parent)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(48, 58)

  button.selBorder = button:CreateTexture(nil, "BACKGROUND")
  button.selBorder:SetPoint("TOPLEFT", 2, -2)
  button.selBorder:SetPoint("BOTTOMRIGHT", button, "TOPRIGHT", -2, -38)
  button.selBorder:SetColorTexture(theme():Unpack("teal"))
  button.selBorder:Hide()

  button.icon = button:CreateTexture(nil, "ARTWORK")
  button.icon:SetSize(34, 34)
  button.icon:SetPoint("TOP", 0, -3)
  button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

  button.label = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  button.label:SetPoint("TOP", button.icon, "BOTTOM", 0, -2)
  button.label:SetTextColor(theme():Unpack("textMuted"))

  button:SetHighlightTexture("Interface\\Buttons\\WHITE8x8", "ADD")
  local hl = button:GetHighlightTexture()
  if hl then
    hl:ClearAllPoints()
    hl:SetPoint("TOPLEFT", button.icon, -1, 1)
    hl:SetPoint("BOTTOMRIGHT", button.icon, 1, -1)
    hl:SetVertexColor(0.0, 0.94, 0.75, 0.15)
  end

  function button:SetDungeon(dungeon, selected)
    self.dungeonId = dungeon.id
    self.icon:SetTexture(CDB:GetModule("UI.Icons"):GetDungeonIcon(dungeon))
    self.label:SetText(CDB:GetModule("Planner.Occurrences"):NavLabel(dungeon))
    self.selBorder:SetShown(selected)
    self.icon:SetDesaturated(not selected)
    self.icon:SetAlpha(selected and 1 or 0.72)
    self.label:SetTextColor(theme():Unpack(selected and "teal" or "textMuted"))
  end

  return button
end

function planner:Initialize()
  if type(CreateFrame) ~= "function" then
    return false
  end
  local db = CDB:GetModule("Database")
  local ui = db:GetUISettings()
  local frame = CreateFrame("Frame", "CooldownBriefPlanner", UIParent, "BackdropTemplate")
  local maxW = (UIParent:GetWidth() or 1100) - 40
  local maxH = (UIParent:GetHeight() or 680) - 60
  frame:SetSize(math.min(1100, maxW), math.min(680, maxH))
  frame:SetClampedToScreen(false)
  frame:SetPoint(
    ui.planner.point or "CENTER",
    UIParent,
    ui.planner.relativePoint or "CENTER",
    ui.planner.x or 0,
    ui.planner.y or 40
  )
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", function(selfFrame)
    selfFrame:StopMovingOrSizing()
    local point, _, relativePoint, x, y = selfFrame:GetPoint(1)
    db:SetUIPosition("planner", {
      point = point,
      relativePoint = relativePoint,
      x = x,
      y = y,
    })
  end)
  frame:SetFrameStrata("DIALOG")
  theme():SetBackdrop(frame, "bg", "borderMuted")
  tinsert(UISpecialFrames, "CooldownBriefPlanner")

  local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -14)
  title:SetText("CooldownBrief")
  title:SetTextColor(theme():Unpack("text"))
  frame.title = title

  local titleRule = frame:CreateTexture(nil, "ARTWORK")
  titleRule:SetColorTexture(theme():Unpack("teal"))
  titleRule:SetSize(160, 2)
  titleRule:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
  frame.titleRule = titleRule

  local subtitle = frame:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  subtitle:SetPoint("LEFT", title, "RIGHT", 10, 0)
  subtitle:SetText("Boss cooldown coverage")
  subtitle:SetTextColor(theme():Unpack("textMuted"))
  frame.subtitle = subtitle

  local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -4, -4)

  local actions = {
    {
      icon = "Interface\\Icons\\INV_Misc_GroupLooking",
      tooltip = "Scan Group",
      tooltipText = "Fill the composition from your current party.",
      onClick = function()
        self:ScanGroup()
      end,
    },
    {
      icon = "Interface\\Icons\\INV_Letter_15",
      tooltip = "Share",
      tooltipText = "Send this profile to the party.",
      onClick = function()
        CDB:GetModule("Comm.Transport"):ShareActive()
      end,
    },
    {
      icon = "Interface\\Icons\\INV_Misc_Spyglass_02",
      tooltip = "Diagnostics",
      tooltipText = "List coverage gaps and cooldown conflicts.",
      onClick = function()
        self:ShowDiagnostics()
      end,
    },
    {
      icon = "Interface\\Icons\\INV_Misc_Gear_01",
      tooltip = "Options",
      tooltipText = "HUD layout, reminder lead time, sound and TTS.",
      onClick = function()
        CDB:GetModule("UI.Options"):Toggle()
      end,
    },
  }

  local prevAction
  for _, action in ipairs(actions) do
    local button = components():IconButton(frame, action)
    if prevAction then
      button:SetPoint("RIGHT", prevAction, "LEFT", -4, 0)
    else
      button:SetPoint("TOPRIGHT", -40, -14)
    end
    prevAction = button
  end

  -- MDT-style dungeon strip
  local dungeonStrip = CreateFrame("Frame", nil, frame)
  dungeonStrip:SetPoint("TOPLEFT", 12, -42)
  dungeonStrip:SetSize(420, 60)
  frame.dungeonStrip = dungeonStrip
  frame.dungeonButtons = {}

  local dungeonName = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  dungeonName:SetPoint("LEFT", dungeonStrip, "RIGHT", 8, 6)
  dungeonName:SetTextColor(theme():Unpack("text"))
  frame.dungeonName = dungeonName

  -- Profile controls (multiple plans per dungeon / group)
  local profileLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  profileLabel:SetPoint("TOPRIGHT", -40, -46)
  profileLabel:SetText("PROFILE")
  profileLabel:SetTextColor(theme():Unpack("teal"))

  local btnLock = components():TextButton(frame, {
    text = "Lock",
    width = 56,
    height = 24,
    primary = true,
    onClick = function()
      CDB:GetModule("Bind"):LockActive()
      self:Refresh()
    end,
  })
  btnLock:SetPoint("TOPRIGHT", -40, -64)
  btnLock:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText("Lock", 1, 1, 1)
    GameTooltip:AddLine("Bind roster slots to real players and arm the combat HUD for this profile.", 0.7, 0.7, 0.75, true)
    GameTooltip:Show()
  end)
  btnLock:HookScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  frame.btnLock = btnLock

  local profileDropdown = CreateFrame("Button", nil, frame, "BackdropTemplate")
  profileDropdown:SetSize(180, 24)
  profileDropdown:SetPoint("RIGHT", btnLock, "LEFT", -6, 0)
  theme():SetBackdrop(profileDropdown, "bgButton", "border")
  profileDropdown.text = profileDropdown:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  profileDropdown.text:SetPoint("LEFT", 8, 0)
  profileDropdown.text:SetPoint("RIGHT", -18, 0)
  profileDropdown.text:SetJustifyH("LEFT")
  profileDropdown.text:SetTextColor(theme():Unpack("text"))
  profileDropdown.arrow = profileDropdown:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  profileDropdown.arrow:SetPoint("RIGHT", -6, 0)
  profileDropdown.arrow:SetText("v")
  profileDropdown.arrow:SetTextColor(theme():Unpack("teal"))
  profileDropdown:SetHighlightTexture("Interface\\Buttons\\WHITE8x8", "ADD")
  local profileHl = profileDropdown:GetHighlightTexture()
  if profileHl then
    profileHl:SetVertexColor(0.0, 0.94, 0.75, 0.12)
  end
  profileDropdown:SetScript("OnClick", function(btn)
    self:OpenProfileDropdown(btn)
  end)
  frame.profileDropdown = profileDropdown

  local btnNew = components():IconButton(frame, {
    size = 24,
    icon = "Interface\\Buttons\\UI-PlusButton-Up",
    crop = false,
    tooltip = "New profile",
    tooltipText = "Another plan for this dungeon, e.g. a second group.",
    onClick = function()
      self:PromptName("New profile", "New profile", function(name)
        local active = CDB:GetModule("Plans"):EnsureActive()
        CDB:GetModule("Plans"):CreateProfile(active.dungeonId, name)
        self.selectedBossId = nil
        self:Refresh()
      end)
    end,
  })
  btnNew:SetPoint("RIGHT", profileDropdown, "LEFT", -6, 0)

  local btnRename = components():IconButton(frame, {
    size = 24,
    icon = "Interface\\Icons\\INV_Misc_Note_01",
    tooltip = "Rename profile",
    onClick = function()
      local active = CDB:GetModule("Plans"):EnsureActive()
      self:PromptName("Rename profile", active.name or "Profile", function(name)
        CDB:GetModule("Plans"):RenameProfile(active.id, name)
        self:Refresh()
      end)
    end,
  })
  btnRename:SetPoint("RIGHT", btnNew, "LEFT", -4, 0)

  local btnDelete = components():IconButton(frame, {
    size = 24,
    icon = "Interface\\Buttons\\UI-GroupLoot-Pass-Up",
    crop = false,
    tooltip = "Delete profile",
    tooltipText = "Removes this profile. The last one is replaced by a fresh default.",
    onClick = function()
      local active = CDB:GetModule("Plans"):EnsureActive()
      CDB:GetModule("Plans"):DeleteProfile(active.id)
      self.selectedBossId = nil
      self:Refresh()
    end,
  })
  btnDelete:SetPoint("RIGHT", btnRename, "LEFT", -4, 0)

  local rosterLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  rosterLabel:SetPoint("TOPLEFT", 16, -112)
  rosterLabel:SetText("COMPOSITION")
  rosterLabel:SetTextColor(theme():Unpack("teal"))
  frame.rosterSlots = {}

  local rosterMod = CDB:GetModule("Roster")
  for index = 1, 5 do
    local slotFrame = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    slotFrame:SetSize(200, 44)
    slotFrame:SetPoint("TOPLEFT", 16 + (index - 1) * 210, -132)
    theme():SetBackdrop(slotFrame, "bgPanel", "borderMuted")

    slotFrame.role = slotFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    slotFrame.role:SetPoint("TOPLEFT", 8, -4)
    slotFrame.role:SetTextColor(theme():Unpack("teal"))
    slotFrame.role:SetText(rosterMod:RoleLabel(rosterMod.STATIC_ROLES[index]))

    slotFrame.icon = slotFrame:CreateTexture(nil, "ARTWORK")
    slotFrame.icon:SetSize(22, 22)
    slotFrame.icon:SetPoint("BOTTOMLEFT", 8, 6)

    slotFrame.dropdown = CreateFrame("Button", nil, slotFrame, "BackdropTemplate")
    slotFrame.dropdown:SetSize(150, 22)
    slotFrame.dropdown:SetPoint("LEFT", slotFrame.icon, "RIGHT", 6, 0)
    theme():SetBackdrop(slotFrame.dropdown, "bgButton", "border")
    slotFrame.dropdown.text = slotFrame.dropdown:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    slotFrame.dropdown.text:SetPoint("LEFT", 8, 0)
    slotFrame.dropdown.text:SetPoint("RIGHT", -18, 0)
    slotFrame.dropdown.text:SetJustifyH("LEFT")
    slotFrame.dropdown.text:SetTextColor(theme():Unpack("text"))
    slotFrame.dropdown.arrow = slotFrame.dropdown:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    slotFrame.dropdown.arrow:SetPoint("RIGHT", -6, 0)
    slotFrame.dropdown.arrow:SetText("v")
    slotFrame.dropdown.arrow:SetTextColor(theme():Unpack("teal"))
    slotFrame.dropdown:SetHighlightTexture("Interface\\Buttons\\WHITE8x8", "ADD")
    local hl = slotFrame.dropdown:GetHighlightTexture()
    if hl then
      hl:SetVertexColor(0.0, 0.94, 0.75, 0.12)
    end
    slotFrame.dropdown:SetScript("OnClick", function(btn)
      self:OpenClassDropdown(index, btn)
    end)

    frame.rosterSlots[index] = slotFrame
  end

  local bossLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  bossLabel:SetPoint("TOPLEFT", 16, -184)
  bossLabel:SetText("BOSS")
  bossLabel:SetTextColor(theme():Unpack("teal"))
  frame.bossButtons = {}

  local status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  status:SetPoint("TOPRIGHT", -16, -188)
  status:SetJustifyH("RIGHT")
  frame.status = status

  local timelineHost = CreateFrame("Frame", nil, frame)
  timelineHost:SetPoint("TOPLEFT", 12, -220)
  timelineHost:SetPoint("BOTTOMRIGHT", -12, 12)
  frame.timelineHost = timelineHost

  timelineHost.bg = timelineHost:CreateTexture(nil, "BACKGROUND", nil, -8)
  timelineHost.bg:SetAllPoints()
  timelineHost.bg:SetColorTexture(0.05, 0.06, 0.08, 1)

  timelineHost.dim = timelineHost:CreateTexture(nil, "BACKGROUND", nil, -7)
  timelineHost.dim:SetAllPoints()
  timelineHost.dim:SetColorTexture(0.02, 0.03, 0.05, 0.55)

  CDB:GetModule("UI.PlanTimeline"):Initialize(timelineHost)
  local tl = CDB:GetModule("UI.PlanTimeline").frame
  if tl then
    tl:SetAllPoints(timelineHost)
  end

  self.frame = frame
  self.selectedBossId = nil
  frame:HookScript("OnHide", function()
    self:HideMenus()
    CDB:GetModule("UI.PlanTimeline"):Hide()
  end)
  frame:Hide()

  CDB:GetModule("EventBus"):On("CDB_ASSIGNMENTS_CHANGED", function()
    if self.frame and self.frame:IsShown() then
      self:Refresh()
    end
  end, self)
  CDB:GetModule("EventBus"):On("CDB_VARIANT_CHANGED", function()
    if self.frame and self.frame:IsShown() then
      self:Refresh()
    end
  end, self)

  return true
end

function planner:HideMenus()
  if self.classMenu then
    self.classMenu:Hide()
  end
  if self.classMenuCatcher then
    self.classMenuCatcher:Hide()
  end
  if self.profileMenu then
    self.profileMenu:Hide()
  end
  if self.profileMenuCatcher then
    self.profileMenuCatcher:Hide()
  end
  if self.namePrompt then
    self.namePrompt:Hide()
  end
end

function planner:Toggle()
  if not self.frame then
    return
  end
  if self.frame:IsShown() then
    self.frame:Hide()
    CDB:GetModule("UI.PlanTimeline"):Hide()
    self:HideMenus()
  else
    CDB:GetModule("Plans"):EnsureActive()
    self:Refresh()
    self.frame:Show()
  end
end

function planner:ScanGroup()
  local slots = CDB:GetModule("Roster"):ScanLive()
  CDB:GetModule("Plans"):SetRoster(slots)
  CDB:Print("Roster scanned into Tank / Healer / DPS slots.")
  self:Refresh()
end

function planner:ShowDiagnostics()
  local issues = CDB:GetModule("Plans"):GetDiagnostics()
  if #issues == 0 then
    CDB:Print("No diagnostics issues.")
    return
  end
  CDB:Print(string.format("%d diagnostic issue(s):", #issues))
  for index, issue in ipairs(issues) do
    if index > 12 then
      CDB:Print("...")
      break
    end
    CDB:Print(string.format("[%s] %s", issue.severity, issue.message))
  end
end

function planner:RefreshStatus()
  local variant = CDB:GetModule("Plans"):GetActive()
  if not variant or not self.frame then
    return
  end
  local issues = CDB:GetModule("Plans"):GetDiagnostics()
  local errors, warns = 0, 0
  for _, issue in ipairs(issues) do
    if issue.severity == "error" then
      errors = errors + 1
    else
      warns = warns + 1
    end
  end
  self.frame.status:SetText(string.format("%s  ·  issues e:%d w:%d", variant.name, errors, warns))
end

function planner:UpdateDungeonBackground(dungeon)
  local host = self.frame and self.frame.timelineHost
  if not host or not host.bg then
    return
  end
  local tex = CDB:GetModule("UI.Assets"):GetDungeonBackground(dungeon)
  if tex then
    host.bg:SetTexture(tex)
    host.bg:SetTexCoord(0.08, 0.92, 0.12, 0.88)
    host.bg:SetDesaturated(false)
    host.bg:SetVertexColor(1, 1, 1, 1)
    host.dim:SetColorTexture(0.02, 0.03, 0.05, 0.58)
  else
    host.bg:SetColorTexture(0.05, 0.06, 0.08, 1)
    host.dim:SetColorTexture(0, 0, 0, 0)
  end
end

function planner:RefreshDungeonStrip(activeDungeonId)
  local occ = CDB:GetModule("Planner.Occurrences")
  local dungeons = occ:ListDungeons()
  local strip = self.frame.dungeonStrip

  for _, button in ipairs(self.frame.dungeonButtons) do
    button:Hide()
  end

  for index, dungeon in ipairs(dungeons) do
    local button = self.frame.dungeonButtons[index]
    if not button then
      button = self:CreateDungeonButton(strip)
      self.frame.dungeonButtons[index] = button
    end
    local selected = dungeon.id == activeDungeonId
    button:SetDungeon(dungeon, selected)
    button:SetScript("OnClick", function()
      if dungeon.id == activeDungeonId then
        return
      end
      CDB:GetModule("Plans"):SelectDungeon(dungeon.id)
      self.selectedBossId = nil
      self:Refresh()
    end)
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", (index - 1) * 52, 0)
    button:Show()
  end
end

function planner:Refresh()
  local variant = CDB:GetModule("Plans"):EnsureActive()
  local occ = CDB:GetModule("Planner.Occurrences")
  local dungeon = occ:GetDungeon(variant.dungeonId)
  local icons = CDB:GetModule("UI.Icons")
  local roster = CDB:GetModule("Roster")

  self:RefreshDungeonStrip(variant.dungeonId)
  self:UpdateDungeonBackground(dungeon)

  if self.frame.dungeonName then
    self.frame.dungeonName:SetText(dungeon and dungeon.name or "")
  end
  if self.frame.profileDropdown then
    self.frame.profileDropdown.text:SetText(variant.name or "Profile")
  end

  for index, slotFrame in ipairs(self.frame.rosterSlots) do
    local slot = variant.rosterSlots[index]
    slotFrame.role:SetText(roster:RoleLabel(roster.STATIC_ROLES[index]))
    if slot and slot.class then
      slotFrame.icon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
      slotFrame.icon:SetTexCoord(classIconCoords(slot.class))
      slotFrame.icon:SetDesaturated(false)
      slotFrame.dropdown.text:SetText(roster:ClassLabel(slot.class))
    else
      slotFrame.icon:SetTexture(icons.FALLBACK)
      slotFrame.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      slotFrame.icon:SetDesaturated(true)
      slotFrame.dropdown.text:SetText("Select class")
    end
  end

  for _, button in ipairs(self.frame.bossButtons) do
    button:Hide()
  end

  local bosses = (dungeon and dungeon.bosses) or {}
  local bossStillValid = false
  for _, boss in ipairs(bosses) do
    if boss.id == self.selectedBossId then
      bossStillValid = true
      break
    end
  end
  if not bossStillValid then
    self.selectedBossId = bosses[1] and bosses[1].id or nil
  end

  for index, boss in ipairs(bosses) do
    local button = self.frame.bossButtons[index]
    if not button then
      button = components():TextButton(self.frame, {
        text = boss.name,
        width = 150,
        height = 24,
      })
      self.frame.bossButtons[index] = button
    end
    button:SetText(boss.name)
    button:SetOnClick(function()
      self.selectedBossId = boss.id
      self:Refresh()
    end)
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", 16 + (index - 1) * 158, -202)
    button:SetSelected(boss.id == self.selectedBossId)
    button:Show()
  end

  local boss = select(1, occ:GetBoss(variant.dungeonId, self.selectedBossId))
  CDB:GetModule("UI.PlanTimeline"):Render(boss)
  self:RefreshStatus()
end
