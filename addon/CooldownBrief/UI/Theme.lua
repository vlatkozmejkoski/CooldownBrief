local _, CDB = ...

-- Ellesmere-inspired dark + teal chrome tokens.
local theme = CDB:RegisterModule("UI.Theme", {})

theme.colors = {
  bg = { 0.08, 0.08, 0.09, 0.96 },       -- near #151516
  bgPanel = { 0.10, 0.10, 0.11, 0.95 },  -- #1a1a1a-ish
  bgButton = { 0.12, 0.12, 0.13, 0.92 },
  bgButtonHover = { 0.16, 0.16, 0.18, 0.95 },
  border = { 0.45, 0.45, 0.48, 1 },      -- light grey border
  borderMuted = { 0.28, 0.28, 0.30, 1 },
  teal = { 0.0, 0.94, 0.75, 1 },         -- #00f0c0
  tealDim = { 0.0, 0.80, 0.64, 1 },      -- #00cca3
  text = { 1, 1, 1, 1 },
  textMuted = { 0.62, 0.62, 0.66, 1 },
  danger = { 0.95, 0.35, 0.35, 1 },
}

function theme:Unpack(name, alpha)
  local c = self.colors[name] or self.colors.text
  return c[1], c[2], c[3], alpha or c[4] or 1
end

function theme:SetBackdrop(frame, bgName, borderName)
  if not frame.SetBackdrop then
    return
  end
  frame:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    edgeSize = 1,
    insets = { left = 0, right = 0, top = 0, bottom = 0 },
  })
  frame:SetBackdropColor(self:Unpack(bgName or "bgPanel"))
  frame:SetBackdropBorderColor(self:Unpack(borderName or "border"))
end
