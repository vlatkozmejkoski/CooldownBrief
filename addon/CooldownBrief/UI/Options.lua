local _, CDB = ...

local options = CDB:RegisterModule("UI.Options", {})

local function theme()
  return CDB:GetModule("UI.Theme")
end

local function components()
  return CDB:GetModule("UI.Components")
end

function options:Initialize()
  if type(CreateFrame) ~= "function" then
    return false
  end
  local frame = CreateFrame("Frame", "CooldownBriefOptions", UIParent, "BackdropTemplate")
  frame:SetSize(340, 480)
  frame:SetPoint("CENTER", 200, 40)
  frame:SetClampedToScreen(false)
  frame:SetFrameStrata("FULLSCREEN_DIALOG")
  frame:SetFrameLevel(20)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  theme():SetBackdrop(frame, "bg", "borderMuted")
  tinsert(UISpecialFrames, "CooldownBriefOptions")

  local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 12, -12)
  title:SetText("Options")
  title:SetTextColor(theme():Unpack("text"))

  local titleRule = frame:CreateTexture(nil, "ARTWORK")
  titleRule:SetColorTexture(theme():Unpack("teal"))
  titleRule:SetSize(120, 2)
  titleRule:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)

  local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -2, -2)
  close:SetScript("OnClick", function()
    frame:Hide()
    local hud = CDB:GetModule("Runtime.HUD")
    if hud.preview then
      hud:ExitPreview()
    end
  end)

  local function addCheck(label, setting, y)
    local check = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    check:SetPoint("TOPLEFT", 12, y)
    check.text = check:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    check.text:SetPoint("LEFT", check, "RIGHT", 4, 0)
    check.text:SetText(label)
    check.text:SetTextColor(theme():Unpack("text"))
    check:SetScript("OnShow", function(self)
      self:SetChecked(CDB:GetModule("Database"):GetSetting(setting) and true or false)
    end)
    check:SetScript("OnClick", function(self)
      CDB:GetModule("Database"):SetSetting(setting, self:GetChecked() and true or false)
      local hud = CDB:GetModule("Runtime.HUD")
      if setting == "hudVisible" then
        if self:GetChecked() then
          hud:Show()
        else
          hud:Hide()
        end
      elseif hud.preview then
        hud:EnterPreview()
      end
    end)
    return check
  end

  addCheck("Show combat HUD", "hudVisible", -52)
  addCheck("Upcoming events timeline", "timelineMode", -82)
  addCheck("Big CD reminders", "remindersEnabled", -112)
  addCheck("Glow on big reminders", "reminderGlow", -142)
  addCheck("Party names on timeline", "partyStrip", -226)
  addCheck("TTS callouts", "ttsEnabled", -256)
  addCheck("Sound cues", "soundEnabled", -286)

  local glowStyleLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  glowStyleLabel:SetPoint("TOPLEFT", 16, -172)
  glowStyleLabel:SetText("GLOW STYLE")
  glowStyleLabel:SetTextColor(theme():Unpack("teal"))

  local function refreshGlowStyle()
    local style = CDB:GetModule("Database"):GetSetting("reminderGlowStyle") or "pixel"
    for _, btn in ipairs(frame.glowStyleButtons or {}) do
      btn:SetSelected(btn._value == style)
    end
  end

  local function setGlowStyle(value)
    CDB:GetModule("Database"):SetSetting("reminderGlowStyle", value)
    refreshGlowStyle()
    local hud = CDB:GetModule("Runtime.HUD")
    if hud.preview then
      hud:EnterPreview()
    end
  end

  frame.glowStyleButtons = {}
  local glowStyles = {
    { value = "pixel", label = "Pixel" },
    { value = "button", label = "Button" },
    { value = "autocast", label = "Shine" },
    { value = "proc", label = "Proc" },
  }
  local glowPrev
  for index, entry in ipairs(glowStyles) do
    local btn = components():TextButton(frame, {
      text = entry.label,
      width = 56,
      height = 22,
      onClick = function()
        setGlowStyle(entry.value)
      end,
    })
    btn._value = entry.value
    if index == 1 then
      btn:SetPoint("TOPLEFT", 16, -192)
    else
      btn:SetPoint("LEFT", glowPrev, "RIGHT", 4, 0)
    end
    frame.glowStyleButtons[#frame.glowStyleButtons + 1] = btn
    glowPrev = btn
  end

  local testTts = components():TextButton(frame, {
    text = "Test TTS",
    width = 80,
    height = 22,
    onClick = function()
      CDB:GetModule("Database"):SetSetting("ttsEnabled", true)
      CDB:GetModule("Runtime.Controller"):Speak("Revival in 5")
      CDB:Print("Spoke test line — enable Text to Speech in Esc → Accessibility if silent.")
    end,
  })
  testTts:SetPoint("TOPRIGHT", -16, -260)

  local leadLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  leadLabel:SetPoint("TOPLEFT", 16, -324)
  leadLabel:SetText("REMINDER LEAD")
  leadLabel:SetTextColor(theme():Unpack("teal"))

  local LEAD_MIN, LEAD_MAX = 1, 10
  local leadUpdating = false

  local function clampLead(value)
    value = math.floor(tonumber(value) or 5)
    if value < LEAD_MIN then
      value = LEAD_MIN
    elseif value > LEAD_MAX then
      value = LEAD_MAX
    end
    return value
  end

  local function setLead(value, source)
    value = clampLead(value)
    leadUpdating = true
    CDB:GetModule("Database"):SetSetting("reminderLead", value)
    if source ~= "slider" and frame.leadSlider then
      frame.leadSlider:SetValue(value)
    end
    if source ~= "edit" and frame.leadEdit then
      frame.leadEdit:SetText(tostring(value))
    end
    leadUpdating = false
  end

  local function refreshLead()
    setLead(CDB:GetModule("Database"):GetSetting("reminderLead") or 5)
  end

  local slider = CreateFrame("Slider", nil, frame, "BackdropTemplate")
  slider:SetOrientation("HORIZONTAL")
  slider:SetSize(200, 16)
  slider:SetPoint("TOPLEFT", 16, -350)
  slider:SetMinMaxValues(LEAD_MIN, LEAD_MAX)
  slider:SetValueStep(1)
  slider:SetObeyStepOnDrag(true)
  theme():SetBackdrop(slider, "bgButton", "borderMuted")
  local thumb = slider:CreateTexture(nil, "OVERLAY")
  thumb:SetSize(12, 18)
  thumb:SetColorTexture(theme():Unpack("teal"))
  slider:SetThumbTexture(thumb)
  slider:SetScript("OnValueChanged", function(_, value)
    if leadUpdating then
      return
    end
    setLead(value, "slider")
  end)
  frame.leadSlider = slider

  local leadLow = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  leadLow:SetPoint("TOPLEFT", slider, "BOTTOMLEFT", 0, -2)
  leadLow:SetText(tostring(LEAD_MIN) .. "s")
  leadLow:SetTextColor(theme():Unpack("textMuted"))

  local leadHigh = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  leadHigh:SetPoint("TOPRIGHT", slider, "BOTTOMRIGHT", 0, -2)
  leadHigh:SetText(tostring(LEAD_MAX) .. "s")
  leadHigh:SetTextColor(theme():Unpack("textMuted"))

  local edit = CreateFrame("EditBox", nil, frame, "BackdropTemplate")
  edit:SetSize(40, 22)
  edit:SetPoint("LEFT", slider, "RIGHT", 10, 0)
  edit:SetAutoFocus(false)
  edit:SetMaxLetters(2)
  edit:SetNumeric(true)
  edit:SetJustifyH("CENTER")
  edit:SetFontObject(GameFontHighlight)
  edit:SetTextInsets(4, 4, 0, 0)
  theme():SetBackdrop(edit, "bgButton", "border")
  edit:SetScript("OnEnterPressed", function(self)
    setLead(self:GetText(), "edit")
    self:ClearFocus()
  end)
  edit:SetScript("OnEditFocusLost", function(self)
    setLead(self:GetText(), "edit")
  end)
  edit:SetScript("OnEscapePressed", function(self)
    self:SetText(tostring(clampLead(CDB:GetModule("Database"):GetSetting("reminderLead") or 5)))
    self:ClearFocus()
  end)
  frame.leadEdit = edit

  local leadUnit = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  leadUnit:SetPoint("LEFT", edit, "RIGHT", 4, 0)
  leadUnit:SetText("s")
  leadUnit:SetTextColor(theme():Unpack("text"))

  local sizeHint = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  sizeHint:SetPoint("TOPLEFT", 16, -390)
  sizeHint:SetPoint("TOPRIGHT", -16, -390)
  sizeHint:SetJustifyH("LEFT")
  sizeHint:SetWordWrap(true)
  sizeHint:SetText("Resize: open Preview, then drag the yellow corner. Rail + icons share one scale. Ability names sit outside to the left. Timeline shows all planned CDs; glow marks yours.")
  sizeHint:SetTextColor(theme():Unpack("textMuted"))

  local previewBtn = components():TextButton(frame, {
    text = "Preview HUD positions",
    width = 180,
    height = 24,
    primary = true,
    onClick = function()
      CDB:GetModule("Runtime.HUD"):TogglePreview()
    end,
  })
  previewBtn:SetPoint("BOTTOMLEFT", 16, 16)

  frame:HookScript("OnShow", function()
    refreshLead()
    refreshGlowStyle()
  end)

  self.frame = frame
  frame:Hide()
  return true
end

function options:Toggle()
  if not self.frame then
    return
  end
  if self.frame:IsShown() then
    self.frame:Hide()
    local hud = CDB:GetModule("Runtime.HUD")
    if hud.preview then
      hud:ExitPreview()
    end
  else
    self.frame:Show()
  end
end
