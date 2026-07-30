local addonName, CDB = ...

CDB.name = addonName
CDB.version = "0.1.0"
CDB.modules = CDB.modules or {}

function CDB:RegisterModule(name, module)
  assert(type(name) == "string" and name ~= "", "module name must be a non-empty string")
  assert(type(module) == "table", "module must be a table")
  assert(self.modules[name] == nil, "module already registered: " .. name)
  self.modules[name] = module
  return module
end

function CDB:GetModule(name)
  return self.modules[name]
end

function CDB:Print(message)
  local prefix = "|cff66ccffCooldownBrief|r: "
  if type(DEFAULT_CHAT_FRAME) == "table" and DEFAULT_CHAT_FRAME.AddMessage then
    DEFAULT_CHAT_FRAME:AddMessage(prefix .. tostring(message))
  elseif type(print) == "function" then
    print(prefix .. tostring(message))
  end
end
