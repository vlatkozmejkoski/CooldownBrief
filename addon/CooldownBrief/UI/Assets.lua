local addonName, CDB = ...

local assets = CDB:RegisterModule("UI.Assets", {})

function assets:GetDungeonBackground(dungeon)
  if not dungeon then
    return nil
  end
  if type(dungeon.backgroundFileID) == "number" then
    return dungeon.backgroundFileID
  end
  if dungeon.abbr then
    return ("Interface\\AddOns\\%s\\Media\\Background\\bg-%s.tga"):format(addonName, dungeon.abbr)
  end
  return nil
end
