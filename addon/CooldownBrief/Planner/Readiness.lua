local _, CDB = ...

local readiness = CDB:RegisterModule("Planner.Readiness", {})

function readiness:GetCooldown(token)
  local data = CDB.Data
  if not data then
    return nil
  end
  for _, cd in ipairs(data.cooldowns or {}) do
    if cd.token == token then
      return cd
    end
  end
  return nil
end

-- assignments: list of { occurrenceId, token, slotId, time, defTime }
function readiness:Simulate(assignments)
  local lastReady = {}
  local results = {}
  local sorted = {}
  for index, assignment in ipairs(assignments or {}) do
    sorted[index] = assignment
  end
  table.sort(sorted, function(a, b)
    local ta = a.defTime or a.time or 0
    local tb = b.defTime or b.time or 0
    if ta == tb then
      return tostring(a.occurrenceId) < tostring(b.occurrenceId)
    end
    return ta < tb
  end)

  for _, assignment in ipairs(sorted) do
    local cd = self:GetCooldown(assignment.token)
    local key = (assignment.slotId or "?") .. ":" .. tostring(assignment.token)
    local at = assignment.defTime or assignment.time or 0
    local readyAt = lastReady[key] or 0
    local ready = at >= readyAt
    local cooldown = cd and cd.cooldown or 0
    results[#results + 1] = {
      occurrenceId = assignment.occurrenceId,
      token = assignment.token,
      slotId = assignment.slotId,
      time = at,
      ready = ready,
      readyAt = readyAt,
      cooldown = cooldown,
    }
    if ready then
      lastReady[key] = at + cooldown
    end
  end
  return results
end

function readiness:IsReady(assignments, occurrenceId, token, slotId, defTime)
  local probe = {}
  for _, assignment in ipairs(assignments or {}) do
    probe[#probe + 1] = assignment
  end
  probe[#probe + 1] = {
    occurrenceId = occurrenceId,
    token = token,
    slotId = slotId,
    defTime = defTime,
    time = defTime,
  }
  local results = self:Simulate(probe)
  for _, result in ipairs(results) do
    if result.occurrenceId == occurrenceId and result.token == token then
      return result.ready, result
    end
  end
  return true
end
