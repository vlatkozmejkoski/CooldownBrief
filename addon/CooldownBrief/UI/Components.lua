local _, CDB = ...

local components = CDB:RegisterModule("UI.Components", {})
local WHITE8X8 = "Interface\\Buttons\\WHITE8x8"

local function theme()
  return CDB:GetModule("UI.Theme")
end

local function wireOnClick(button)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:SetScript("OnClick", function(self, mouseButton)
    if type(self._onClick) == "function" then
      self._onClick(self, mouseButton)
    end
  end)
end

local TextButtonMixin = {}

function TextButtonMixin:SetText(text)
  self.label:SetText(text or "")
end

function TextButtonMixin:GetText()
  return self.label:GetText()
end

function TextButtonMixin:SetOnClick(fn)
  self._onClick = fn
  wireOnClick(self)
end

function TextButtonMixin:SetPrimary(on)
  local t = theme()
  self._primary = on and true or false
  if self._selected then
    return
  end
  if on then
    self:SetBackdropBorderColor(t:Unpack("teal"))
    self.label:SetTextColor(t:Unpack("teal"))
  else
    self:SetBackdropBorderColor(t:Unpack("border"))
    self.label:SetTextColor(t:Unpack("text"))
  end
end

-- Visual selection only — never Disable(), or clicks/text break.
function TextButtonMixin:SetSelected(on)
  local t = theme()
  self._selected = on and true or false
  if on then
    self:SetBackdropColor(0.0, 0.55, 0.45, 0.35)
    self:SetBackdropBorderColor(t:Unpack("teal"))
    self.label:SetTextColor(t:Unpack("text"))
  else
    self:SetBackdropColor(t:Unpack("bgButton"))
    if self._primary then
      self:SetBackdropBorderColor(t:Unpack("teal"))
      self.label:SetTextColor(t:Unpack("teal"))
    else
      self:SetBackdropBorderColor(t:Unpack("border"))
      self.label:SetTextColor(t:Unpack("text"))
    end
  end
end

function components:TextButton(parent, opts)
  opts = opts or {}
  local t = theme()
  local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
  button:SetSize(opts.width or 90, opts.height or 24)
  button:EnableMouse(true)
  t:SetBackdrop(button, "bgButton", opts.primary and "teal" or "border")

  button.label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  button.label:SetPoint("CENTER", 0, 0)
  button.label:SetJustifyH("CENTER")
  button.label:SetTextColor(t:Unpack(opts.primary and "teal" or "text"))
  if opts.textSize then
    local path, _, flags = button.label:GetFont()
    if path then
      button.label:SetFont(path, opts.textSize, flags)
    end
  end
  button.label:SetText(opts.text or "")

  button:SetHighlightTexture(WHITE8X8, "ADD")
  local hl = button:GetHighlightTexture()
  if hl then
    hl:SetAllPoints()
    hl:SetVertexColor(0.0, 0.94, 0.75, 0.12)
  end

  button:HookScript("OnEnter", function(self)
    if not self._selected then
      self:SetBackdropColor(t:Unpack("bgButtonHover"))
    end
  end)
  button:HookScript("OnLeave", function(self)
    if self._selected then
      self:SetBackdropColor(0.0, 0.55, 0.45, 0.35)
    else
      self:SetBackdropColor(t:Unpack("bgButton"))
    end
  end)

  Mixin(button, TextButtonMixin)
  button._primary = opts.primary and true or false
  button._selected = false
  button:SetOnClick(opts.onClick)
  return button
end

local IconButtonMixin = {}

function IconButtonMixin:SetOnClick(fn)
  self._onClick = fn
  wireOnClick(self)
end

function IconButtonMixin:SetTooltip(title, description)
  self._tooltipTitle = title
  self._tooltipText = description
end

function IconButtonMixin:SetPrimary(on)
  local t = theme()
  self._primary = on and true or false
  self:SetBackdropBorderColor(t:Unpack(self._primary and "teal" or "border"))
end

--- Compact square action button: icon + hover tooltip, no text label.
function components:IconButton(parent, opts)
  opts = opts or {}
  local t = theme()
  local size = opts.size or 26
  local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
  button:SetSize(size, size)
  button:EnableMouse(true)
  t:SetBackdrop(button, "bgButton", opts.primary and "teal" or "border")

  button.icon = button:CreateTexture(nil, "ARTWORK")
  button.icon:SetPoint("TOPLEFT", 3, -3)
  button.icon:SetPoint("BOTTOMRIGHT", -3, 3)
  if opts.crop ~= false then
    button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  end
  if opts.icon then
    button.icon:SetTexture(opts.icon)
  end
  if opts.iconColor then
    button.icon:SetVertexColor(unpack(opts.iconColor))
  end

  button:SetHighlightTexture(WHITE8X8, "ADD")
  local hl = button:GetHighlightTexture()
  if hl then
    hl:SetAllPoints()
    hl:SetVertexColor(0.0, 0.94, 0.75, 0.14)
  end

  button:HookScript("OnEnter", function(self)
    self:SetBackdropColor(t:Unpack("bgButtonHover"))
    if self._tooltipTitle then
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      GameTooltip:SetText(self._tooltipTitle, 1, 1, 1)
      if self._tooltipText then
        GameTooltip:AddLine(self._tooltipText, 0.7, 0.7, 0.75, true)
      end
      GameTooltip:Show()
    end
  end)
  button:HookScript("OnLeave", function(self)
    self:SetBackdropColor(t:Unpack("bgButton"))
    GameTooltip:Hide()
  end)

  Mixin(button, IconButtonMixin)
  button._primary = opts.primary and true or false
  button:SetTooltip(opts.tooltip, opts.tooltipText)
  button:SetOnClick(opts.onClick)
  return button
end

local ImageButtonMixin = {}

function ImageButtonMixin:SetImage(tex)
  self.image:SetTexture(tex)
end

function ImageButtonMixin:SetText(text)
  self.label:SetText(text or "")
end

function ImageButtonMixin:SetSelected(on)
  local t = theme()
  self._selected = on and true or false
  self.selBorder:SetShown(self._selected)
  self.image:SetDesaturated(not self._selected)
  self.image:SetAlpha(self._selected and 1 or 0.7)
  if self._selected then
    self.selBorder:SetColorTexture(t:Unpack("teal"))
  end
end

function ImageButtonMixin:SetOnClick(fn)
  self._onClick = fn
end

function components:ImageButton(parent, opts)
  opts = opts or {}
  local t = theme()
  local size = opts.size or 28
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(opts.width or size, opts.height or size)

  button.selBorder = button:CreateTexture(nil, "BACKGROUND")
  button.selBorder:SetPoint("TOPLEFT", -1, 1)
  button.selBorder:SetPoint("BOTTOMRIGHT", 1, -1)
  button.selBorder:SetColorTexture(t:Unpack("teal"))
  button.selBorder:Hide()

  button.image = button:CreateTexture(nil, "ARTWORK")
  button.image:SetAllPoints()
  if opts.crop ~= false then
    button.image:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  end

  if opts.textBanner then
    button.banner = button:CreateTexture(nil, "ARTWORK", nil, 1)
    button.banner:SetColorTexture(0, 0, 0, 0.75)
    button.banner:SetPoint("BOTTOMLEFT")
    button.banner:SetPoint("BOTTOMRIGHT")
    button.banner:SetHeight((opts.textSize or 10) + 3)
  end

  button.label = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  button.label:SetPoint("BOTTOM", 0, opts.textBanner and 1 or 2)
  button.label:SetTextColor(1, 1, 1, 1)
  button.label:SetShadowColor(0, 0, 0, 1)
  button.label:SetShadowOffset(1, -1)
  if opts.textSize then
    local path, _, flags = button.label:GetFont()
    button.label:SetFont(path, opts.textSize, flags)
  end

  button:SetHighlightTexture(WHITE8X8, "ADD")
  local hl = button:GetHighlightTexture()
  if hl then
    hl:SetVertexColor(0.0, 0.94, 0.75, 0.12)
  end

  Mixin(button, ImageButtonMixin)
  if opts.image then
    button:SetImage(opts.image)
  end
  if opts.text then
    button:SetText(opts.text)
  end
  button._onClick = opts.onClick
  wireOnClick(button)
  return button
end

local PlusButtonMixin = {}

function PlusButtonMixin:SetOnClick(fn)
  self._onClick = fn
end

function components:PlusButton(parent, opts)
  opts = opts or {}
  local t = theme()
  local size = opts.size or 24
  local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
  button:SetSize(size, size)
  t:SetBackdrop(button, "bgButton", "border")

  button.label = button:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  button.label:SetPoint("CENTER", 0, 1)
  button.label:SetTextColor(t:Unpack("teal"))
  button.label:SetText(opts.text or "+")

  button:SetHighlightTexture(WHITE8X8, "ADD")
  local hl = button:GetHighlightTexture()
  if hl then
    hl:SetVertexColor(0.0, 0.94, 0.75, 0.15)
  end

  Mixin(button, PlusButtonMixin)
  button._onClick = opts.onClick
  wireOnClick(button)
  return button
end
