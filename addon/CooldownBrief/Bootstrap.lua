local addonName, CDB = ...

local bootstrap = CDB:RegisterModule("Bootstrap", {})

local eventBus = CDB:GetModule("EventBus")

eventBus:On("ADDON_LOADED", function(loadedAddonName)
  if loadedAddonName ~= addonName then
    return
  end
  eventBus:UnregisterGameEvent("ADDON_LOADED")

  local database = CDB:GetModule("Database")
  database:Initialize(_G.CooldownBriefDB)

  local logger = CDB:GetModule("Logger")
  logger:SetLevel(database:GetSetting("logLevel"))

  CDB:GetModule("SlashCommands"):Initialize()

  local modules = {
    "Comm.Transport",
    "Capture",
    "Runtime.HUD",
    "Runtime.Controller",
    "UI.PlannerFrame",
    "UI.Options",
  }
  for _, moduleName in ipairs(modules) do
    local module = CDB:GetModule(moduleName)
    if module and type(module.Initialize) == "function" then
      local ok, errorMessage = pcall(module.Initialize, module)
      if not ok then
        logger:Error("%s initialization failed: %s", moduleName, tostring(errorMessage))
      end
    end
  end

  bootstrap.loaded = true
  CDB:Print("Loaded. Type /cdb to open the planner.")
end, bootstrap)

eventBus:RegisterGameEvent("ADDON_LOADED")
