local _, CDB = ...

local codec = CDB:RegisterModule("Comm.Codec", {})
local PREFIX = "CDB1."

local function getLibDeflate()
  local LibStub = _G.LibStub
  if not LibStub then
    return nil
  end
  return LibStub:GetLibrary("LibDeflate", true)
end

local function serialize(value)
  local kind = type(value)
  if kind == "nil" then
    return "n"
  elseif kind == "boolean" then
    return value and "B" or "b"
  elseif kind == "number" then
    return "N" .. tostring(value) .. ";"
  elseif kind == "string" then
    return "S" .. tostring(#value) .. ":" .. value
  elseif kind == "table" then
    local parts = { "T" }
    local count = 0
    for key, item in pairs(value) do
      count = count + 1
      parts[#parts + 1] = serialize(key)
      parts[#parts + 1] = serialize(item)
    end
    parts[1] = "T" .. tostring(count) .. ":"
    return table.concat(parts)
  end
  error("unsupported type " .. kind)
end

local function deserialize(text, index)
  index = index or 1
  local tag = text:sub(index, index)
  if tag == "n" then
    return nil, index + 1
  elseif tag == "B" then
    return true, index + 1
  elseif tag == "b" then
    return false, index + 1
  elseif tag == "N" then
    local ending = text:find(";", index + 1, true)
    local number = tonumber(text:sub(index + 1, ending - 1))
    return number, ending + 1
  elseif tag == "S" then
    local colon = text:find(":", index + 1, true)
    local length = tonumber(text:sub(index + 1, colon - 1))
    local startAt = colon + 1
    local finishAt = startAt + length - 1
    return text:sub(startAt, finishAt), finishAt + 1
  elseif tag == "T" then
    local colon = text:find(":", index + 1, true)
    local count = tonumber(text:sub(index + 1, colon - 1))
    local cursor = colon + 1
    local result = {}
    for _ = 1, count do
      local key
      key, cursor = deserialize(text, cursor)
      local value
      value, cursor = deserialize(text, cursor)
      result[key] = value
    end
    return result, cursor
  end
  error("bad serialize tag at " .. tostring(index))
end

local function toBase64(raw)
  local lib = getLibDeflate()
  if lib then
    return lib:EncodeForPrint(raw)
  end
  return raw
end

local function fromBase64(text)
  local lib = getLibDeflate()
  if lib then
    return lib:DecodeForPrint(text)
  end
  return text
end

function codec:Encode(variant)
  local util = CDB:GetModule("Util")
  local payload = util.DeepCopy(variant)
  payload.bindings = nil
  local serialized = serialize(payload)
  local lib = getLibDeflate()
  local compressed = serialized
  if lib then
    compressed = lib:CompressDeflate(serialized, { level = 8 }) or serialized
  end
  return PREFIX .. toBase64(compressed)
end

function codec:Decode(text)
  text = CDB:GetModule("Util").Trim(text or "")
  if text:sub(1, #PREFIX) ~= PREFIX then
    return nil, "missing CDB1. prefix"
  end
  local body = text:sub(#PREFIX + 1)
  local ok, decoded = pcall(fromBase64, body)
  if not ok or not decoded then
    return nil, "base64 decode failed"
  end
  local lib = getLibDeflate()
  local raw = decoded
  if lib then
    local inflated = lib:DecompressDeflate(decoded)
    if inflated then
      raw = inflated
    end
  end
  local success, variant = pcall(deserialize, raw, 1)
  if not success or type(variant) ~= "table" then
    return nil, "deserialize failed"
  end
  return variant
end
