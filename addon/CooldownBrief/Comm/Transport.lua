local _, CDB = ...

local transport = CDB:RegisterModule("Comm.Transport", {})
transport.PREFIX = "CDBRIEF"
transport.MAX_LEN = 240

function transport:Initialize()
  if type(C_ChatInfo) ~= "table" or not C_ChatInfo.RegisterAddonMessagePrefix then
    return false
  end
  pcall(C_ChatInfo.RegisterAddonMessagePrefix, self.PREFIX)
  local bus = CDB:GetModule("EventBus")
  bus:On("CHAT_MSG_ADDON", function(prefix, message, _, sender)
    if prefix ~= self.PREFIX then
      return
    end
    self:OnMessage(message, sender)
  end, self)
  bus:RegisterGameEvent("CHAT_MSG_ADDON")
  self.buffers = {}
  return true
end

function transport:Channel()
  if IsInRaid and IsInRaid() then
    return "RAID"
  end
  if IsInGroup and IsInGroup() then
    return "PARTY"
  end
  return nil
end

function transport:SendRaw(payload)
  local channel = self:Channel()
  if not channel or not C_ChatInfo or not C_ChatInfo.SendAddonMessage then
    CDB:Print("Not in a group; use export string instead.")
    return false
  end
  local total = math.ceil(#payload / self.MAX_LEN)
  for index = 1, total do
    local chunk = payload:sub((index - 1) * self.MAX_LEN + 1, index * self.MAX_LEN)
    C_ChatInfo.SendAddonMessage(self.PREFIX, string.format("%d/%d:%s", index, total, chunk), channel)
  end
  return true
end

function transport:ShareActive()
  local plans = CDB:GetModule("Plans")
  local codec = CDB:GetModule("Comm.Codec")
  local variant = plans:GetActive()
  if not variant then
    CDB:Print("No active variant to share.")
    return
  end
  local encoded = codec:Encode(variant)
  if self:SendRaw("PLAN:" .. encoded) then
    CDB:Print("Shared variant to group.")
  end
  CDB:Print("Export: " .. encoded)
  if ChatFrameUtil and ChatFrameUtil.InsertLink then
    -- no-op; string printed for copy
  end
end

function transport:SendAck(variantId)
  self:SendRaw("ACK:" .. tostring(variantId))
end

function transport:OnMessage(message, sender)
  local index, total, body = message:match("^(%d+)/(%d+):(.*)$")
  if not index then
    return
  end
  index = tonumber(index)
  total = tonumber(total)
  local key = tostring(sender)
  self.buffers[key] = self.buffers[key] or { total = total, parts = {} }
  local buffer = self.buffers[key]
  buffer.parts[index] = body
  local complete = true
  local chunks = {}
  for i = 1, buffer.total do
    if not buffer.parts[i] then
      complete = false
      break
    end
    chunks[i] = buffer.parts[i]
  end
  if not complete then
    return
  end
  self.buffers[key] = nil
  local payload = table.concat(chunks)
  if payload:sub(1, 5) == "PLAN:" then
    local encoded = payload:sub(6)
    local variant, err = CDB:GetModule("Comm.Codec"):Decode(encoded)
    if not variant then
      CDB:Print("Failed to receive plan from " .. tostring(sender) .. ": " .. tostring(err))
      return
    end
    local imported = CDB:GetModule("Plans"):ImportVariant(variant)
    CDB:Print("Received plan from " .. tostring(sender) .. ": " .. tostring(imported.name))
    self:SendAck(imported.id)
    CDB:GetModule("Bind"):OfferBind(imported)
  elseif payload:sub(1, 4) == "ACK:" then
    local variantId = payload:sub(5)
    local acks = CDB:GetModule("Database"):GetAcks()
    acks[sender] = { variantId = variantId, at = time and time() or 0 }
    CDB:GetModule("Database"):SetAcks(acks)
    CDB:GetModule("EventBus"):Emit("CDB_ACK", sender, variantId)
  end
end
