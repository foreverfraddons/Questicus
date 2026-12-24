-- Questicus: the object the game's soft targeting picked (read only - Questicus sets no targeting settings).
-- Highlights (lights on ore, herbs, quest objects, chests and the bobber) are EverArrow's now: it is what turns
-- the game's soft targeting on. Questicus only reads what the game picked, for recording objects (Record.lua,
-- Collect.lua) and for telling whether a spot's object is there (Spots.lua).
-- Also gives the game back the targeting settings Questicus' old Highlights changed, once (QuesticusDB.glow.orig),
-- unless EverArrow already took them over. The rest of QuesticusDB.glow / QuesticusChar.glowCats stays for
-- EverArrow to bring the highlight settings over.
local Q = Questicus
local S = Q.Secret
local SF = {}
Q.Soft = SF

local SOFT = "softinteract"
local UNIT = SOFT

-- the object the game picked. Asked as "softinteract" on some clients; on this one that unit stays empty for
-- objects - their nameplate's unit ("nameplate3") is the way to it
function SF.Find()
  if UnitExists and UnitExists(SOFT) then UNIT = SOFT return true end
  if C_NamePlate and C_NamePlate.GetNamePlates then
    local okP, plates = pcall(C_NamePlate.GetNamePlates)
    local obj
    for _, p in ipairs(okP and type(plates) == "table" and plates or {}) do
      local tok = rawget(p, "namePlateUnitToken") or rawget(p, "unitToken")
      if type(tok) == "string" and not S(tok) then
        local okS, same = pcall(UnitIsUnit, tok, SOFT)
        if okS and not S(same) and same == true then UNIT = tok return true end
        if not obj and UnitIsGameObject then
          local okO, isObj = pcall(UnitIsGameObject, tok)
          if okO and not S(isObj) and isObj == true then obj = tok end
        end
      end
    end
    if obj then UNIT = obj return true end
  end
  UNIT = SOFT
  return false
end
function SF.Unit() return UNIT end

local function getc(n)
  local f = (C_CVar and C_CVar.GetCVar) or GetCVar
  if not f then return end
  local ok, v = pcall(f, n)
  if ok and v ~= nil and not S(v) then return v end
end
SF.GetCVar = getc

-- the game picks the nearest object all around you, out to this many yards (nil: it doesn't, or not that far)
function SF.AllAround()
  if getc("SoftTargetInteract") ~= "3" then return nil end
  if (tonumber(getc("SoftTargetInteractArc") or "") or 0) < 2 then return nil end
  return tonumber(getc("SoftTargetInteractRange") or "") or 15
end

-- ------------------------------------------------------------------ the old Highlights' targeting settings, given back
local function restore()
  local g = Q.db and Q.db.glow
  local orig = type(g) == "table" and g.orig
  if type(orig) ~= "table" then return true end
  if InCombatLockdown and InCombatLockdown() then return false end
  local set = (C_CVar and C_CVar.SetCVar) or SetCVar
  if not set then return true end
  for n, v in pairs(orig) do
    if type(n) == "string" and v ~= nil and getc(n) ~= nil and getc(n) ~= tostring(v) then pcall(set, n, tostring(v)) end
  end
  g.orig = nil
  return true
end
SF.Restore = restore
local waiting = false
Q:On("PLAYER_LOGIN", function()
  if not restore() then waiting = true end
end)
Q:On("PLAYER_REGEN_ENABLED", function()
  if waiting and restore() then waiting = false end
end)

Q:Command("glow", "highlights are EverArrow's now", function()
  Q:Print(Q.L["Highlights are moving to EverArrow: look for them in its settings."])
end)
