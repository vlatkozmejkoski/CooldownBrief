local _, CDB = ...

local slashCommands = CDB:RegisterModule("SlashCommands", {})
slashCommands.handlers = {}
slashCommands.aliases = { "/cdb", "/cooldownbrief" }

local function normalize(message)
  local command, arguments = string.match(message or "", "^%s*(%S*)%s*(.-)%s*$")
  return string.lower(command or ""), arguments or ""
end

function slashCommands:Register(command, callback, owner)
  assert(type(command) == "string", "slash command must be a string")
  assert(type(callback) == "function", "slash command callback must be a function")
  command = string.lower(command)
  assert(self.handlers[command] == nil, "slash command already registered: " .. command)
  self.handlers[command] = { callback = callback, owner = owner }
end

function slashCommands:Dispatch(message)
  local command, arguments = normalize(message)
  local handler = self.handlers[command] or self.handlers[""]
  if not handler then
    CDB:Print("Unknown command. Try /cdb help")
    return false
  end
  local ok, errorMessage = pcall(handler.callback, arguments, command)
  if not ok then
    CDB:GetModule("Logger"):Error("slash command failed: %s", tostring(errorMessage))
    return false
  end
  return true
end

function slashCommands:Initialize()
  if type(_G) ~= "table" then
    return false
  end
  _G.SlashCmdList = _G.SlashCmdList or {}
  _G.SLASH_COOLDOWNBRIEF1 = self.aliases[1]
  _G.SLASH_COOLDOWNBRIEF2 = self.aliases[2]
  _G.SlashCmdList.COOLDOWNBRIEF = function(message)
    self:Dispatch(message)
  end

  self:Register("", function()
    local frame = CDB:GetModule("UI.PlannerFrame")
    if frame then
      frame:Toggle()
    end
  end)

  self:Register("help", function()
    CDB:Print("Commands: help, status, share, import, lock, scan, gather, macros, hud, hudinfo, preview, remind, options, test, tts, scale")
  end)

  self:Register("status", function()
    local db = CDB:GetModule("Database")
    local variants = db:GetVariants()
    local count = 0
    for _ in pairs(variants) do
      count = count + 1
    end
    CDB:Print(string.format(
      "v%s | variants=%d | active=%s | bound=%s",
      CDB.version,
      count,
      tostring(db:GetActiveVariantId() or "none"),
      db:GetBoundPlan() and "yes" or "no"
    ))
    local acks = CDB:GetModule("Bind"):AckSummary()
    if #acks == 0 then
      CDB:Print("Acks: none yet")
    else
      CDB:Print("Acks:")
      for index, line in ipairs(acks) do
        if index > 8 then
          CDB:Print("...")
          break
        end
        CDB:Print("  " .. line)
      end
    end
    local capture = db.data.capture
    if capture and capture.lastScan then
      CDB:Print(string.format(
        "Last scan: %s (%s) zone=%s",
        tostring(capture.lastScan.encounterName),
        tostring(capture.lastScan.encounterID),
        tostring(capture.lastScan.zoneID)
      ))
    end
  end)

  self:Register("share", function()
    local transport = CDB:GetModule("Comm.Transport")
    if transport then
      transport:ShareActive()
    end
  end)

  self:Register("import", function(arguments)
    local codec = CDB:GetModule("Comm.Codec")
    local plans = CDB:GetModule("Plans")
    if not codec or not plans then
      return
    end
    local variant, err = codec:Decode(arguments)
    if not variant then
      CDB:Print("Import failed: " .. tostring(err))
      return
    end
    plans:ImportVariant(variant)
    CDB:Print("Imported variant " .. tostring(variant.name or variant.id))
  end)

  self:Register("lock", function()
    local bind = CDB:GetModule("Bind")
    if bind then
      bind:LockActive()
    end
  end)

  self:Register("scan", function()
    local capture = CDB:GetModule("Capture")
    if capture then
      capture:Scan()
    end
  end)

  self:Register("gather", function()
    local capture = CDB:GetModule("Capture")
    if capture then
      capture:ToggleGather()
    end
  end)

  self:Register("macros", function()
    local macros = CDB:GetModule("Macros")
    if macros then
      macros:Rebuild()
    end
  end)

  self:Register("hud", function()
    local hud = CDB:GetModule("Runtime.HUD")
    if hud then
      hud:Toggle()
    end
  end)

  self:Register("remind", function(arguments)
    local hud = CDB:GetModule("Runtime.HUD")
    if hud then
      hud:DemoReminders(tonumber(arguments) or 5)
    end
  end)

  self:Register("hudinfo", function()
    local db = CDB:GetModule("Database")
    local hud = CDB:GetModule("Runtime.HUD")
    local runtime = CDB:GetModule("Runtime.Controller")
    local plan = runtime:GetPlan()
    local mySlots = plan and CDB:GetModule("Bind"):MySlotIds(plan) or {}
    local slotList = {}
    for slotId in pairs(mySlots) do
      slotList[#slotList + 1] = slotId
    end
    table.sort(slotList)
    CDB:Print(string.format(
      "hudVisible=%s timeline=%s reminders=%s lead=%ss",
      tostring(db:GetSetting("hudVisible")),
      tostring(db:GetSetting("timelineMode")),
      tostring(db:GetSetting("remindersEnabled")),
      tostring(db:GetSetting("reminderLead"))
    ))
    CDB:Print(string.format(
      "active=%s boss=%s plan=%s mySlots=%s myCDs=%d",
      tostring(runtime.active),
      tostring(runtime.boss and runtime.boss.name or "none"),
      tostring(plan and plan.name or "none"),
      (#slotList > 0 and table.concat(slotList, ",") or "none"),
      #(runtime.queue or {})
    ))
  end)

  self:Register("preview", function()
    local hud = CDB:GetModule("Runtime.HUD")
    if hud then
      hud:TogglePreview()
    end
  end)

  self:Register("options", function()
    local options = CDB:GetModule("UI.Options")
    if options then
      options:Toggle()
    end
  end)

  self:Register("test", function()
    local runtime = CDB:GetModule("Runtime.Controller")
    if runtime then
      runtime:StartTest()
    end
  end)

  self:Register("tts", function(arguments)
    local runtime = CDB:GetModule("Runtime.Controller")
    if not runtime then
      return
    end
    local text = arguments and arguments ~= "" and arguments or "Fortifying Brew in 5"
    CDB:GetModule("Database"):SetSetting("ttsEnabled", true)
    if runtime:Speak(text) then
      CDB:Print("TTS playing: " .. text)
    end
  end)

  self:Register("scale", function(arguments)
    local hud = CDB:GetModule("Runtime.HUD")
    if not hud then
      return
    end
    if arguments and arguments ~= "" then
      local value = tonumber(arguments)
      if not value then
        CDB:Print(string.format("Usage: /cdb scale 0.5  — sizes the timeline (%.2g–%.2g). Reminders: drag-resize in preview.", 0.35, 2.5))
        return
      end
      local scale = hud:SetScale(value)
      CDB:Print(string.format("Timeline sized to %.2f× base. Drag corners in /cdb preview for fine control.", scale))
    else
      CDB:Print(string.format(
        "Timeline ~%.2f× base. Prefer /cdb preview → drag yellow corners (timeline & reminders are independent).",
        hud:GetScale()
      ))
    end
  end)

  return true
end
