local _, CDB = ...

local util = CDB:RegisterModule("Util", {})

function util.DeepCopy(value, seen)
  if type(value) ~= "table" then
    return value
  end
  seen = seen or {}
  if seen[value] then
    return seen[value]
  end
  local copy = {}
  seen[value] = copy
  for key, item in pairs(value) do
    copy[util.DeepCopy(key, seen)] = util.DeepCopy(item, seen)
  end
  return copy
end

function util.Round(value, decimals)
  local mult = 10 ^ (decimals or 0)
  return math.floor(value * mult + 0.5) / mult
end

function util.FormatTime(seconds)
  seconds = math.max(0, math.floor(seconds + 0.5))
  local minutes = math.floor(seconds / 60)
  local rem = seconds % 60
  return string.format("%d:%02d", minutes, rem)
end

function util.Trim(text)
  return (tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

--- Midnight secret-value helpers. Secret numbers still report type "number",
--- but tainted code cannot compare or arithmetic them.
function util.IsSecret(value)
  return type(issecretvalue) == "function" and issecretvalue(value) and true or false
end

function util.ReadableNumber(value)
  if value == nil or util.IsSecret(value) then
    return nil
  end
  if type(canaccessvalue) == "function" and not canaccessvalue(value) then
    return nil
  end
  if type(value) ~= "number" then
    return nil
  end
  return value
end
