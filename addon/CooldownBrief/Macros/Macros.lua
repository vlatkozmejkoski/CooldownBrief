local _, CDB = ...

local macros = CDB:RegisterModule("Macros", {})
macros.PREFIX = "CDB_"

function macros:Rebuild()
  if type(CreateMacro) ~= "function" then
    CDB:Print("Macros unavailable out of game context.")
    return
  end

  -- Purge old CDB_ macros
  local count = GetNumMacros and GetNumMacros() or 0
  for index = count, 1, -1 do
    local name = GetMacroInfo(index)
    if name and name:sub(1, #self.PREFIX) == self.PREFIX then
      DeleteMacro(index)
    end
  end

  local plan = CDB:GetModule("Runtime.Controller"):GetPlan()
  if not plan then
    CDB:Print("No plan for macros.")
    return
  end

  local readiness = CDB:GetModule("Planner.Readiness")
  local created = 0
  for _, assignment in ipairs(plan.assignments or {}) do
    local cd = readiness:GetCooldown(assignment.token)
    if cd then
      local binding = plan.bindings and plan.bindings[assignment.slotId]
      local who = binding and binding.name or assignment.slotId or "?"
      local body = string.format(
        "/yell %s: %s on %s @ %s",
        who,
        cd.short or cd.name,
        assignment.label or assignment.occurrenceId,
        CDB:GetModule("Util").FormatTime(assignment.defTime or assignment.time or 0)
      )
      local macroName = self.PREFIX .. tostring(created + 1)
      local ok = pcall(CreateMacro, macroName, "INV_Misc_QuestionMark", body, false)
      if ok then
        created = created + 1
      end
      if created >= 10 then
        break
      end
    end
  end
  CDB:Print(string.format("Created %d yell macros (CDB_#).", created))
end
