local _, CDB = ...

local logger = CDB:RegisterModule("Logger", {})
logger.level = "WARN"

local LEVELS = { DEBUG = 10, INFO = 20, WARN = 30, ERROR = 40, OFF = 100 }

function logger:SetLevel(level)
  if LEVELS[level] then
    self.level = level
  end
end

function logger:Log(level, message, ...)
  if (LEVELS[level] or 100) < (LEVELS[self.level] or 30) then
    return
  end
  local formatted = message
  if select("#", ...) > 0 then
    formatted = string.format(message, ...)
  end
  CDB:Print(string.format("[%s] %s", level, formatted))
end

function logger:Debug(message, ...)
  self:Log("DEBUG", message, ...)
end

function logger:Info(message, ...)
  self:Log("INFO", message, ...)
end

function logger:Warn(message, ...)
  self:Log("WARN", message, ...)
end

function logger:Error(message, ...)
  self:Log("ERROR", message, ...)
end
