-- How far your riding is, and what the next step costs you (user 2026-12-30: "the riding suggestion isn't detecting my current level of riding ... this
-- character true riding goal would be the next level of riding"). Riding is no profession, so the list of your professions never names it: what tells is
-- the skill itself, the riding trainer's own window, and how fast you go on a mount.
-- Prices and levels: WoW: Forever's trainers ask 100 gold at level 40 and 1,000 gold at level 60, 10% less from Honored with your own people on
-- (Warcraft Tavern, wowforever.be, raiddex, December 2026; ForeverDB's 90 and 900 are what an Honored player saw).
local Q = Questicus
local L = Q.L
local RD = {}
Q.Riding = RD
local max, min = math.max, math.min
-- { skill, the spell you have then, what the trainer teaches it with, level, copper, its name in English }
RD.RANKS = { { 75, 33388, 33389, 40, 1000000, "Apprentice Riding" }, { 150, 33391, 33392, 60, 10000000, "Journeyman Riding" } }
-- your own people's faction, by race: Honored there makes it cheaper
local HOME = { [1] = 72, [2] = 76, [3] = 47, [4] = 69, [5] = 68, [6] = 81, [7] = 54, [8] = 530 }
local HONORED = 5
-- a paladin's or warlock's own quests bring the mount and the riding, at 40 and at 60: nothing to save for
local FREE = { PALADIN = true, WARLOCK = true }

local function num(v) if v == nil or Q.Secret(v) then return nil end return tonumber(v) end
local function said(f, ...) local ok, v = pcall(f or function() end, ...); return ok and not Q.Secret(v) and v == true end
local function knows(spell)
  if said(IsPlayerSpell, spell) or said(IsSpellKnown, spell) then return true end
  local B = C_SpellBook
  return B and (said(B.IsSpellKnown, spell) or said(B.IsSpellInSpellBook, spell)) or false
end
local function spellName(id)
  local ok, n = pcall(C_Spell and C_Spell.GetSpellName or GetSpellInfo or function() end, id)
  return ok and not Q.Secret(n) and type(n) == "string" and n ~= "" and n or nil
end
function RD.Name(i) return spellName(RD.RANKS[i][2]) or L[RD.RANKS[i][6]] end
local function level() return Q.player and Q.player.level or 1 end
-- (what the game said once stays: riding is never unlearned. Below its level it can't be: a new character with an old one's name)
local guess = 0
local function kept() local r = Q.char and tonumber(Q.char.ride) or 0; while r > 0 and level() < (RD.RANKS[r] or RD.RANKS[2])[4] do r = r - 1 end return min(2, r) end
local function seen(i)
  if not Q.char or kept() >= i then return end
  Q.char.ride = i
  if Q.Hub then Q.Hub.Soon() end
end
-- (what only looks like it - a mount that works, how fast it goes - counts until you log out, and is never written down)
local function looks(i) if i > guess then guess = i; if Q.Hub then Q.Hub.Soon() end end end
-- a mount of yours that you may use right now: the first step is learned (asked at most every ten seconds: the list is long)
local asked, owns = -100, false
local function mountUsable()
  local J = C_MountJournal
  if level() < 40 or not (J and J.GetMountIDs and J.GetMountInfoByID) then return false end
  local now = GetTime and GetTime() or 0
  if now - asked < 10 then return owns end
  asked, owns = now, false
  local ok, ids = pcall(J.GetMountIDs)
  for _, id in ipairs(ok and type(ids) == "table" and ids or {}) do
    local ok2, _, _, _, _, usable, _, _, _, _, _, got = pcall(J.GetMountInfoByID, id)
    if ok2 and not Q.Secret(usable) and not Q.Secret(got) and usable == true and got == true then owns = true; break end
  end
  return owns
end
function RD.Forget() asked, guess = -100, 0 end
-- 0 none, 1 Apprentice, 2 Journeyman
function RD.Rank()
  local r = 0
  for i, e in ipairs(RD.RANKS) do if i > r and (knows(e[2]) or knows(e[3])) then r = i end end
  local v = num((Q.Quests.Skills and Q.Quests.Skills() or {})[762]) or 0
  if v >= 150 then r = max(r, 2) elseif v >= 75 then r = max(r, 1) end
  if r > 0 then seen(r) end
  if r == 2 then return r end
  -- (the rest never below its level)
  local said = r
  r = max(kept(), guess)
  if r == 0 and said == 0 and mountUsable() then r = 1 end
  while r > 0 and level() < RD.RANKS[r][4] do r = r - 1 end
  return max(r, said)
end
-- the next step: { i, name, level, copper, honored = 10% less because of your standing, own = the trainer told you this price }; nil: nothing to save for
function RD.Next()
  if FREE[Q.player and Q.player.class or ""] then return nil end
  local i = RD.Rank() + 1
  local e = RD.RANKS[i]
  if not e then return nil end
  local st = HOME[Q.player.race or 0] and Q.Farm and Q.Farm.Standing(HOME[Q.player.race])
  local hon = (st or 0) >= HONORED
  local p = Q.char and type(Q.char.rideCost) == "table" and Q.char.rideCost[i]
  -- (asked before you were Honored: it has become cheaper since)
  if type(p) == "table" and tonumber(p[1]) and (p[2] or false) == hon then return { i = i, name = RD.Name(i), level = e[4], cost = p[1], honored = hon and p[1] < e[5], own = true } end
  return { i = i, name = RD.Name(i), level = e[4], cost = hon and e[5] * 0.9 or e[5], honored = hon }
end

-- the riding trainer's window: what you have, and what the rest costs
function RD.Trainer()
  if not (GetNumTrainerServices and GetTrainerServiceInfo and Q.char) then return end
  local ok, n = pcall(GetNumTrainerServices)
  for k = 1, ok and num(n) or 0 do
    local ok2, name, a, b = pcall(GetTrainerServiceInfo, k)
    for i = 1, #RD.RANKS do
      if ok2 and not Q.Secret(name) and name and name == spellName(RD.RANKS[i][2]) then
        local used = not Q.Secret(a) and a == "used" or not Q.Secret(b) and b == "used"
        if used then seen(i)
        else
          local ok3, c = pcall(GetTrainerServiceCost or error, k)
          c = ok3 and num(c)
          if c and c > 0 then
            if type(Q.char.rideCost) ~= "table" then Q.char.rideCost = {} end
            local home = HOME[Q.player.race or 0]
            Q.char.rideCost[i] = { c, ((home and Q.Farm.Standing(home) or 0) or 0) >= HONORED }
          end
        end
      end
    end
  end
end
Q:On("TRAINER_SHOW", function() Q.After(0.4, RD.Trainer) end)
Q:On("TRAINER_UPDATE", function() Q.Throttle("ride-trainer", 0.5, RD.Trainer) end)

-- on a mount: how fast you may go tells the skill (on foot 7 yards a second, +60%, +100%)
function RD.Speed()
  if RD.off or level() < 40 or Q.OnTaxi and Q.OnTaxi() or not said(IsMounted) then return end
  if UnitInVehicle and (said(UnitInVehicle, "player")) then return end
  local ok, _, run = pcall(GetUnitSpeed or error, "player")
  run = ok and num(run)
  if not run then return end
  if level() >= 60 and run > 13.9 and run < 17 then looks(2) elseif run > 11.1 and run < 13.9 then looks(1) end
end
local function mounted() if max(kept(), guess) < 2 then Q.Throttle("ride-speed", 1.5, RD.Speed) end end
Q:On("PLAYER_MOUNT_DISPLAY_CHANGED", mounted)
Q:On("SKILL_LINES_CHANGED", function() if Q.Hub then Q.Hub.Soon() end end)
