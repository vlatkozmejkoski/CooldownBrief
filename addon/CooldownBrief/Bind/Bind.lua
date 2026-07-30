local _, CDB = ...

local bind = CDB:RegisterModule("Bind", {})

local function slotById(plan, slotId)
  for _, slot in ipairs(plan.rosterSlots or {}) do
    if slot.id == slotId then
      return slot
    end
  end
  return nil
end

local function playerIdentity()
  local _, classFile = UnitClass and UnitClass("player")
  local role = UnitGroupRolesAssigned and UnitGroupRolesAssigned("player") or "NONE"
  role = ({ TANK = "TANK", HEALER = "HEALER", DAMAGER = "DAMAGER" })[role]
  if not role and GetSpecialization and GetSpecializationRole then
    local specIndex = GetSpecialization()
    if specIndex then
      role = ({ TANK = "TANK", HEALER = "HEALER", DAMAGER = "DAMAGER" })[GetSpecializationRole(specIndex)]
    end
  end
  return {
    guid = UnitGUID and UnitGUID("player"),
    name = UnitName and UnitName("player"),
    class = classFile,
    role = role,
  }
end

--- Score how well a live member fills a planned slot.
--- Class match beats role-only so a Brewmaster marked DPS still locks to the
--- Monk tank slot instead of an empty DPS slot.
local function matchScore(slot, member)
  if not member or not member.guid then
    return -1
  end
  if slot.class then
    if member.class ~= slot.class then
      return -1
    end
    if slot.role and member.role == slot.role then
      return 3
    end
    return 2
  end
  if slot.role and member.role == slot.role then
    return 1
  end
  return -1
end

function bind:MatchSlotsToGroup(rosterSlots)
  local members = CDB:GetModule("Roster"):ListLiveMembers()
  local bindings = {}
  local used = {}

  local function bindBest(slot, minScore)
    local bestMember
    local best = minScore - 1
    for _, member in ipairs(members) do
      if not used[member.guid] then
        local score = matchScore(slot, member)
        if score >= minScore and score > best then
          best = score
          bestMember = member
        end
      end
    end
    if not bestMember then
      return false
    end
    bindings[slot.id] = {
      guid = bestMember.guid,
      name = bestMember.name,
      class = bestMember.class,
      role = bestMember.role,
      spec = bestMember.spec,
    }
    used[bestMember.guid] = true
    return true
  end

  -- Pass 1: slots with a planned class (exact role preferred, class-only ok).
  for _, slot in ipairs(rosterSlots or {}) do
    if slot.class then
      bindBest(slot, 2)
    end
  end
  -- Pass 2: empty-class slots by role only.
  for _, slot in ipairs(rosterSlots or {}) do
    if not slot.class and not bindings[slot.id] then
      bindBest(slot, 1)
    end
  end
  return bindings
end

function bind:LockActive()
  local plans = CDB:GetModule("Plans")
  local variant = plans:EnsureActive()
  local bindings = self:MatchSlotsToGroup(variant.rosterSlots)
  variant.bindings = bindings
  variant.updatedAt = time and time() or os.time()
  CDB:GetModule("Database"):SaveVariant(variant)

  local util = CDB:GetModule("Util")
  local bound = util.DeepCopy(variant)
  bound.lockedAt = time and time() or os.time()
  CDB:GetModule("Database"):SetBoundPlan(bound)
  CDB:GetModule("Macros"):Rebuild()
  CDB:Print("Locked plan and bound slots to party members.")
  local unbound = 0
  for _, slot in ipairs(variant.rosterSlots) do
    if slot.class and not bindings[slot.id] then
      unbound = unbound + 1
    end
  end
  if unbound > 0 then
    CDB:Print(string.format("%d slot(s) remain unbound.", unbound))
  end
  local me = playerIdentity()
  for slotId, binding in pairs(bindings) do
    if me.guid and binding.guid == me.guid then
      local slot = slotById(variant, slotId)
      CDB:Print(string.format(
        "You are bound to %s (%s %s).",
        tostring(slotId),
        tostring(slot and slot.class or binding.class or "?"),
        tostring(slot and slot.role or binding.role or "?")
      ))
      break
    end
  end
  return bound
end

function bind:OfferBind(variant)
  local util = CDB:GetModule("Util")
  local copy = util.DeepCopy(variant)
  copy.bindings = self:MatchSlotsToGroup(copy.rosterSlots)
  CDB:GetModule("Database"):SetBoundPlan(copy)
  CDB:GetModule("Macros"):Rebuild()
end

function bind:MySlotIds(plan)
  plan = plan or CDB:GetModule("Database"):GetBoundPlan() or CDB:GetModule("Plans"):GetActive()
  local mySlots = {}
  if not plan then
    return mySlots
  end

  local me = playerIdentity()
  local boundSlots = {}
  for slotId, binding in pairs(plan.bindings or {}) do
    if (me.guid and binding.guid == me.guid)
      or (me.name and binding.name and binding.name:find(me.name, 1, true)) then
      boundSlots[slotId] = true
    end
  end

  local classSlots = {}
  local classRoleSlots = {}
  for _, slot in ipairs(plan.rosterSlots or {}) do
    if me.class and slot.class == me.class then
      classSlots[slot.id] = true
      if not slot.role or not me.role or slot.role == me.role then
        classRoleSlots[slot.id] = true
      end
    end
  end

  -- Trust a lock only when it lands on your classed slot. A Brewmaster locked
  -- onto an empty DPS slot must not suppress the Monk tank assignments.
  for slotId in pairs(boundSlots) do
    if not next(classSlots) or classSlots[slotId] then
      mySlots[slotId] = true
    end
  end

  if not next(mySlots) then
    local pick = classRoleSlots
    if not next(pick) then
      pick = classSlots
    end
    if not next(pick) then
      pick = boundSlots
    end
    for slotId in pairs(pick) do
      mySlots[slotId] = true
    end
  end
  return mySlots
end

function bind:MyAssignments(plan)
  plan = plan or CDB:GetModule("Database"):GetBoundPlan() or CDB:GetModule("Plans"):GetActive()
  if not plan then
    return {}
  end
  local mySlots = self:MySlotIds(plan)
  local mine = {}
  for _, assignment in ipairs(plan.assignments or {}) do
    if assignment.slotId and mySlots[assignment.slotId] then
      mine[#mine + 1] = assignment
    end
  end
  table.sort(mine, function(a, b)
    return (a.defTime or a.time or 0) < (b.defTime or b.time or 0)
  end)
  return mine
end

function bind:AckSummary()
  local acks = CDB:GetModule("Database"):GetAcks()
  local lines = {}
  for sender, info in pairs(acks) do
    lines[#lines + 1] = string.format("%s ack=%s", tostring(sender), tostring(info.variantId))
  end
  return lines
end
