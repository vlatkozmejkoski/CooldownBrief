local _, CDB = ...

local eventBus = CDB:RegisterModule("EventBus", {})
eventBus.listeners = {}
eventBus.gameEvents = {}
local unpackValues = unpack or table.unpack

local function reportError(message)
  local logger = CDB:GetModule("Logger")
  if logger then
    logger:Error("event callback failed: %s", tostring(message))
  end
end

function eventBus:On(event, callback, owner)
  assert(type(event) == "string" and event ~= "", "event must be a non-empty string")
  assert(type(callback) == "function", "callback must be a function")
  local listener = { callback = callback, owner = owner }
  local listeners = self.listeners[event]
  if not listeners then
    listeners = {}
    self.listeners[event] = listeners
  end
  listeners[#listeners + 1] = listener
  return listener
end

function eventBus:Off(event, listenerOrOwner)
  local listeners = self.listeners[event]
  if not listeners then
    return
  end
  for index = #listeners, 1, -1 do
    local listener = listeners[index]
    if listener == listenerOrOwner or listener.owner == listenerOrOwner then
      table.remove(listeners, index)
    end
  end
end

function eventBus:Emit(event, ...)
  local listeners = self.listeners[event]
  if not listeners then
    return
  end
  local snapshot = {}
  for index = 1, #listeners do
    snapshot[index] = listeners[index]
  end
  local arguments = { n = select("#", ...), ... }
  for index = 1, #snapshot do
    local listener = snapshot[index]
    local ok, message = xpcall(function()
      listener.callback(unpackValues(arguments, 1, arguments.n))
    end, tostring)
    if not ok then
      reportError(message)
    end
  end
end

function eventBus:RegisterGameEvent(event)
  if not self.frame then
    return false
  end
  if not self.gameEvents[event] then
    local ok = pcall(self.frame.RegisterEvent, self.frame, event)
    if not ok then
      return false
    end
    self.gameEvents[event] = true
  end
  return true
end

function eventBus:UnregisterGameEvent(event)
  if self.frame and self.gameEvents[event] then
    pcall(self.frame.UnregisterEvent, self.frame, event)
    self.gameEvents[event] = nil
  end
end

function eventBus:Initialize()
  if self.frame or type(CreateFrame) ~= "function" then
    return self.frame ~= nil
  end
  local ok, frame = pcall(CreateFrame, "Frame")
  if not ok or not frame then
    return false
  end
  self.frame = frame
  self.frame:SetScript("OnEvent", function(_, event, ...)
    self:Emit(event, ...)
  end)
  return true
end

eventBus:Initialize()
