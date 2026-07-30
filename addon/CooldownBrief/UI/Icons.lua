local _, CDB = ...

local icons = CDB:RegisterModule("UI.Icons", {})
icons.FALLBACK = 134400

--- Texture for a spell, or nil when the spell is unknown to this client.
function icons:ResolveSpellIcon(spellID)
  if type(spellID) ~= "number" then
    return nil
  end
  if C_Spell and C_Spell.GetSpellTexture then
    local tex = C_Spell.GetSpellTexture(spellID)
    if tex then
      return tex
    end
  end
  if GetSpellTexture then
    local tex = GetSpellTexture(spellID)
    if tex then
      return tex
    end
  end
  return nil
end

function icons:GetSpellIcon(spellID)
  return self:ResolveSpellIcon(spellID) or self.FALLBACK
end

function icons:GetCooldownIcon(token)
  local readiness = CDB:GetModule("Planner.Readiness")
  local cd = readiness and readiness:GetCooldown(token)
  if not cd then
    return self.FALLBACK
  end
  return self:GetSpellIcon(cd.spellID)
end

--- Assignment icons carry a token and sometimes a spellID. A spellID must
--- never be handed to SetTexture directly; it is not a FileDataID.
function icons:GetAssignmentIcon(token, spellID)
  if token then
    local readiness = CDB:GetModule("Planner.Readiness")
    local cd = readiness and readiness:GetCooldown(token)
    local tex = cd and self:ResolveSpellIcon(cd.spellID)
    if tex then
      return tex
    end
  end
  return self:ResolveSpellIcon(spellID) or self.FALLBACK
end

function icons:GetDungeonIcon(dungeon)
  if not dungeon then
    return self.FALLBACK
  end
  -- Spell textures always exist; a hand-picked FileDataID may not.
  local tex = self:ResolveSpellIcon(dungeon.iconSpellID)
  if tex then
    return tex
  end
  if dungeon.icon then
    return dungeon.icon
  end
  return self.FALLBACK
end

function icons:Crop(texture)
  if texture and texture.SetTexCoord then
    texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  end
end
