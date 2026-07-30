local _, CDB = ...

local diagnostics = CDB:RegisterModule("Planner.Diagnostics", {})

function diagnostics:Analyze(variant, occurrencesByBoss)
  local issues = {}
  if not variant then
    return issues
  end

  local assignments = variant.assignments or {}
  local rosterSlots = variant.rosterSlots or {}
  local readiness = CDB:GetModule("Planner.Readiness")
  local roster = CDB:GetModule("Roster")

  local covered = {}
  local byOccurrence = {}
  for _, assignment in ipairs(assignments) do
    covered[assignment.occurrenceId] = true
    byOccurrence[assignment.occurrenceId] = byOccurrence[assignment.occurrenceId] or {}
    local list = byOccurrence[assignment.occurrenceId]
    list[#list + 1] = assignment
  end

  for bossId, occList in pairs(occurrencesByBoss or {}) do
    for _, occ in ipairs(occList) do
      if occ.allowedInPlan and not covered[occ.id] then
        issues[#issues + 1] = {
          kind = "uncovered",
          severity = "warn",
          bossId = bossId,
          occurrenceId = occ.id,
          message = string.format(
            "Uncovered: %s %s @ %s",
            occ.bossName or "?",
            occ.label or occ.name,
            CDB:GetModule("Util").FormatTime(occ.time)
          ),
        }
      end
      local assigned = byOccurrence[occ.id]
      if assigned and #assigned > 1 then
        local tokens = {}
        for _, item in ipairs(assigned) do
          tokens[#tokens + 1] = item.token
        end
        -- Multiple CDs on one hit is allowed; flag only same token twice.
        local seen = {}
        for _, item in ipairs(assigned) do
          local key = (item.slotId or "") .. ":" .. item.token
          if seen[key] then
            issues[#issues + 1] = {
              kind = "double_book",
              severity = "error",
              occurrenceId = occ.id,
              message = string.format("Double-booked %s on %s", item.token, occ.label or occ.id),
            }
          end
          seen[key] = true
        end
      end
    end
  end

  local sim = readiness:Simulate(assignments)
  for _, result in ipairs(sim) do
    if not result.ready then
      issues[#issues + 1] = {
        kind = "cooldown_conflict",
        severity = "error",
        occurrenceId = result.occurrenceId,
        token = result.token,
        message = string.format(
          "%s not ready at %s (ready at %s)",
          result.token,
          CDB:GetModule("Util").FormatTime(result.time),
          CDB:GetModule("Util").FormatTime(result.readyAt)
        ),
      }
    end
  end

  for _, assignment in ipairs(assignments) do
    local slot = nil
    for _, candidate in ipairs(rosterSlots) do
      if candidate.id == assignment.slotId then
        slot = candidate
        break
      end
    end
    local matchedSlot, cd = roster:FindSlotForCooldown(rosterSlots, assignment.token)
    if not cd then
      issues[#issues + 1] = {
        kind = "unknown_token",
        severity = "error",
        message = "Unknown cooldown token: " .. tostring(assignment.token),
      }
    elseif not matchedSlot then
      issues[#issues + 1] = {
        kind = "missing_capability",
        severity = "error",
        message = string.format("%s not available in current composition", assignment.token),
      }
    elseif assignment.slotId and slot and not roster:CooldownMatchesSlot(cd, slot) then
      issues[#issues + 1] = {
        kind = "slot_mismatch",
        severity = "error",
        message = string.format("%s does not match slot %s", assignment.token, assignment.slotId),
      }
    end
  end

  if variant.bindings then
    for _, slot in ipairs(rosterSlots) do
      if slot.class and not variant.bindings[slot.id] then
        issues[#issues + 1] = {
          kind = "unbound",
          severity = "warn",
          slotId = slot.id,
          message = string.format("Slot %s (%s) is unbound", slot.id, slot.class or "?"),
        }
      end
    end
  end

  table.sort(issues, function(a, b)
    if a.severity == b.severity then
      return tostring(a.message) < tostring(b.message)
    end
    return a.severity < b.severity
  end)
  return issues
end
