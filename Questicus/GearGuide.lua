-- Questicus gear guide: what to wear at level 60 and where to get it, for your class and role (user 2026-12-22: "Post 60
-- gearing guide tailored to each class, deep research for in depth class guides online, for quest, bis etc etc."; his
-- choice: every item ranked with Questicus' own weights, the ones class guides name too marked).
-- GearList.lua holds the lists; the percentage beside an item is worked out live against what you wear (Gear.lua).
-- Pages: "To do" (user 2026-12-22: "a list of things to do and items to go after and guide the player to do whatever they
-- choose and if they have that slot prebis or that quest done mark it done, and track a percentage of endgame stuff to do
-- everything including getting best in slot enchants"): your best next steps, then gear, enchants, quests and keys,
-- professions and raid gear with what's done and a percentage; "Before raids", "Raids", "PvP": the lists. All of it for the
-- spec you picked (GG.Specs asks when you haven't). A click on an item leads you to it: its quest, its dungeon, its vendor or - for a
-- crafted one - EyeKneed's shopping list.
local Q = Questicus
local L = Q.L
local T = Q.T
local D = Q.Data
local P = Q.Planner
local GL = Q.GearList
local GG = {}
Q.GearGuide = GG

local SLOTS = { "head", "neck", "shoulder", "back", "chest", "wrist", "hands", "waist", "legs", "feet", "finger", "trinket",
  "onehand", "offhand", "twohand", "ranged", "relic" }
local SLOT_NAMES = { head = "Head", neck = "Neck", shoulder = "Shoulders", back = "Back", chest = "Chest", wrist = "Wrists",
  hands = "Hands", waist = "Waist", legs = "Legs", feet = "Feet", finger = "Rings", trinket = "Trinkets", onehand = "One-handed weapons",
  offhand = "Off hand", twohand = "Two-handed weapons", ranged = "Ranged", relic = "Relic" }
local PAGES = { { "plan", "To do" }, { "pre", "Before raids" }, { "raid", "Raids" }, { "pvp", "PvP" } }

local function side() local f = Q.player.faction; return (f == "H" or f == "Horde") and "H" or "A" end

-- ------------------------------------------------------------------ the lists, read once
local items                       -- [id] = { side = "A" / "H" / nil, src = { { kind, a, b }, ... } }
function GG.Item(id)
  if not items then
    items = {}
    for _, line in ipairs(GL.ITEMS) do
      for e in line:gmatch("[^|]+") do
        local i, sd, src = e:match("^(%d+)@?([AH]?)=(.*)$")
        if i then
          local r = { side = sd ~= "" and sd or nil, src = {} }
          for s in src:gmatch("[^;]+") do
            local k, a, b = s:match("^(%a)(%d*):?(%d*)")
            r.src[#r.src + 1] = { k, tonumber(a), tonumber(b), id = tonumber(i), own = s:find("!", 1, true) ~= nil or nil }
          end
          items[tonumber(i)] = r
        end
      end
    end
  end
  -- (else one of the lists for the levels before)
  return items[id] or Q.GearLevel and Q.GearLevel.Item(id)
end
local function listKey(role) return Q.player.class .. ":" .. Q.GearWeights.Spec(role) end
-- a source of the lists that takes PvP: honor, a battleground's reputation or its supply officer, a battleground's quest
-- (user 2026-12-24: "Pvp filter needs to be added so the user can turn off pvp item suggestions")
local BGFAC = { [509] = true, [510] = true, [889] = true, [890] = true, [729] = true, [730] = true, [2798] = true, [2799] = true }
function GG.IsPvP(s)
  if s.pvp == nil then
    local k = s[1]
    if k == "v" then
      local fac = s.id and Q.Farm and Q.Farm.RepOf(s.id)
      s.pvp = fac ~= nil and BGFAC[fac] == true
    else s.pvp = k == "p" or k == "r" and BGFAC[s[2]] == true or k == "q" and Q.Planner.StaticKind(s[2]) == "pvp" end
  end
  return s.pvp
end
-- are PvP items suggested? (off: the banner among the sources, and the switch above the lists for 60)
function GG.PvPOn() return not (type(Q.char.gearKindsOff) == "table" and Q.char.gearKindsOff.p) end
function GG.SetPvP(on)
  if type(Q.char.gearKindsOff) ~= "table" then Q.char.gearKindsOff = {} end
  Q.char.gearKindsOff.p = not on or nil
  GG.Stale()
end
-- not to be suggested: PvP items are off, and it can't be had any other way (what you wear or have stays)
function GG.NoPvP(id)
  if GG.PvPOn() then return false end
  local r, any = GG.Item(id), false
  for _, s in ipairs(r and r.src or {}) do if GG.Mine(s) then if GG.IsPvP(s) then any = true else return false end end end
  return any and not (Q.Gear.IsWornID(id) or GG.Have(id))
end
-- part of the key of what is kept: which PvP items of the lists you have while they're left out
function GG.PvPKey(role)
  if GG.PvPOn() then return "" end
  local n, best = {}, GL.BEST[listKey(role)] or {}
  for _, slot in ipairs(GG.SLOTS) do for id in (best[slot] and best[slot].pre or ""):gmatch("%d+") do if GG.NoPvP(tonumber(id)) then n[#n + 1] = id end end end
  return ":nopvp" .. table.concat(n, ",")
end
-- { { id, named by guides }, ... } of a slot and page, for your side, best first
function GG.List(role, slot, page)
  local best = GL.BEST[listKey(role)]
  local s = best and best[slot] and best[slot][page]
  local out = {}
  for id, star in (s or ""):gmatch("(%d+)(%*?)") do
    id = tonumber(id)
    local r = GG.Item(id)
    if r and (not r.side or r.side == side()) and (page == "pvp" or not GG.NoPvP(id)) then out[#out + 1] = { id, star ~= "" } end
  end
  return out
end
-- (GG.view = "pvp" while a PvP page is drawn: your spec with its PvP weights)
function GG.Role()
  local r = GG.role or Q.Gear:Role()
  return GG.view == "pvp" and r .. "@pvp" or r
end
-- draws something for PvP; the view goes back also when it fails
function GG.AsPvP(on, fn, ...)
  if not on then return fn(...) end
  local held = GG.view
  GG.view = "pvp"
  local ok, a, b, c = pcall(fn, ...)
  GG.view = held
  if not ok then error(a, 0) end
  return a, b, c
end
local function twoOne(role) return GG.TWO_ONE[Q.GearWeights.Spec(role)] end

-- ------------------------------------------------------------------ where an item comes from
local function factionName(id)
  if C_Reputation and C_Reputation.GetFactionDataByID then
    local ok, d = pcall(C_Reputation.GetFactionDataByID, id)
    if ok and type(d) == "table" and type(d.name) == "string" and not Q.Secret(d.name) then return d.name end
  end
  local n = D.db and D.db.rfac and D.db.rfac[id]
  return type(n) == "string" and n or L["a reputation"]
end
-- (ForeverDB doesn't have every raid boss and drop by name yet)
local function npcName(id)
  local n = D.db and D.db.npc[id]
  return n and n[1] and n[1] ~= "" and D:Name("c" .. id) or GL.NPC[id] or L["a boss"]
end
function GG.Name(id)
  local n = Q.GetItemInfo(id)
  if n then return n end
  local r = D.db and D.db.item[id]
  return r and r[1] and r[1] ~= "" and D:Name("i" .. id) or GL.NAME[id] or ("item " .. id)
end
local function areaName(id)
  local n = id and id > 0 and C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(id)
  if type(n) == "string" and n ~= "" then return n end
  local a = D.db and D.db.area and D.db.area[id]
  return type(a) == "table" and a[1] or nil
end
-- what honor buys (class guides and the vendors, December 2026): honor, marks and whose, PvP rank; `up`: the seal that makes the blue piece epic
local AB, WG, AV, DI = 3358, 3277, 2597, 16606
GG.PVP = {
  ["1:1"] = { 9000, 15, AV }, ["1:3"] = { 6350, 10, AB }, ["1:5"] = { 9350, 15, AB }, ["1:6"] = { 4500, 10, WG }, ["1:7"] = { 7500, 10, WG },
  ["1:8"] = { 6000, 10, AB }, ["1:9"] = { 9000, 15, WG }, ["1:10"] = { 7500, 10, DI },
  ["5:1"] = { up = 2650, rank = 13 }, ["5:3"] = { up = 2250, rank = 12 }, ["5:5"] = { up = 2650, rank = 13 }, ["5:6"] = { up = 1200, rank = 8 },
  ["5:7"] = { up = 2250, rank = 10 }, ["5:8"] = { up = 1500, rank = 8 }, ["5:9"] = { up = 2650, rank = 12 }, ["5:10"] = { up = 1500, rank = 9 },
  ["2"] = { 5250, rank = 2 }, ["3"] = { 4500, 10, AB, rank = 3 }, ["4"] = { 7500, 10, DI, rank = 4 },
  ["6"] = { 22500, 20, AV, rank = 14 }, ["7"] = { 12000, 10, DI, rank = 14 }, ["8"] = { 10500, 10, DI, rank = 14 },
}
-- the door of the hall their vendors stand in: Champions' Hall in Stormwind, the Hall of Legends in Orgrimmar
GG.PVPHALL = { A = { i = 0, x = -8762, y = 403, area = 2918 }, H = { i = 1, x = 1637, y = -4243, area = 2917 } }
local BG = { [AB] = "Arathi Basin", [WG] = "Warsong Gulch", [AV] = "Alterac Valley", [DI] = "Darkspear Islands" }
local function pvpText(a, b)
  local p = GG.PVP[a and (b and a .. ":" .. b or tostring(a)) or ""]
  if not p then return L["PvP vendors"] end
  local function big(v) return BreakUpLargeNumbers and BreakUpLargeNumbers(v) or tostring(v) end
  local function price(x)
    local h = big(x[1])
    return x[2] and L("%s Honor and %d marks (%s)", h, x[2], areaName(x[3]) or BG[x[3]]) or L("%s Honor", h)
  end
  if p.up then return price(GG.PVP["1:" .. b]) .. ", " .. L("then its seal: %s Honor at PvP rank %d", big(p.up), p.rank) end
  return price(p) .. (p.rank and ", " .. L("PvP rank %d", p.rank) or "")
end
local STAND = { [4] = "Neutral", [5] = "Friendly", [6] = "Honored", [7] = "Revered", [8] = "Exalted" }
function GG.SrcText(s)
  local k, a, b = s[1], s[2], s[3]
  if k == "q" then
    local i = Q.Quests:Info(a)
    local rec = D.db and D.db.quest and D.db.quest[a]
    local n = i and i.title or D:LocalName("q" .. a) or rec and type(rec[1]) == "string" and rec[1] ~= "" and rec[1]
    return n and L("Quest: %s", n) or L["A quest"]
  elseif k == "d" then
    local z = areaName(b)
    if a and a > 0 then return npcName(a) .. (z and (" - " .. z) or "") end
    return z and L("Drops in %s", z) or L["World drop"]
  elseif k == "c" then
    return GG.CraftText(s)
  elseif k == "s" then return L["Dungeon Set 2"]
  elseif k == "r" then return s.id and Q.Farm and Q.Farm.RepText(s.id) or factionName(a) .. " - " .. L[STAND[b] or "Friendly"]
  elseif k == "v" then
    -- (what it costs beyond gold: Reals, a standing)
    local cost = s.id and Q.Farm and Q.Farm.COST[s.id]
    local rep = s.id and not cost and Q.Farm and Q.Farm.RepText(s.id)
    -- (a standing you still need comes first: a narrow row cuts off the end)
    if rep then
      local fac, stand = Q.Farm.RepOf(s.id)
      local who = L("Sold by %s", npcName(a))
      return Q.Farm.ToGo(fac, stand) > 0 and rep .. " - " .. who or who .. " - " .. rep
    end
    return L("Sold by %s", npcName(a)) .. (cost and " - " .. L("%d Reals", cost) or "")
  elseif k == "p" then return pvpText(a, b) end
end
-- is a source for your side? (a quest: by the races that can take it)
function GG.Mine(s)
  if s[1] == "v" then return not ((s[3] == 1 and side() == "H") or (s[3] == 2 and side() == "A")) end
  if s[1] == "q" then
    local x = D:QuestExtra(s[2])
    return x == nil or Q.Quests.RaceOK(x[1] or 0, Q.player.race, Q.player.faction)
  end
  return true
end
-- only to be had from a craft, and not for you: the profession you'd need and don't have. Its crafter alone can wear it, or none was for
-- sale when the auction house was read (GearCraft.lua)
function GG.OwnCraft(id)
  local r = GG.Item(id)
  local line, own
  for _, s in ipairs(r and r.src or {}) do
    if s[1] ~= "c" then return nil end
    line, own = s[2], s.own
  end
  return line and GG.LeftOut(line, own, id) or nil
end
-- the sources that are for you, as text
function GG.Where(id)
  local r = GG.Item(id)
  local t = {}
  for _, s in ipairs(r and r.src or {}) do
    if GG.Mine(s) then
      local x = GG.SrcText(s)
      if x and #t < 2 then t[#t + 1] = x end
    end
  end
  return #t > 0 and table.concat(t, ", ") or L["Source not known yet"]
end

-- the same for a narrow row: what honor buys in a few words
function GG.WhereShort(id)
  local r = GG.Item(id)
  for _, s in ipairs(r and r.src or {}) do
    local p = s[1] == "p" and GG.PVP[s[2] and (s[3] and s[2] .. ":" .. s[3] or tostring(s[2])) or ""]
    if p then
      local blue = p.up and GG.PVP["1:" .. s[3]] or p
      local h = blue[1] + (p.up or 0)
      return p.rank and L("PvP rank %d, %s Honor", p.rank, tostring(h)) or L("%s Honor, %d marks", tostring(h), blue[2] or 0)
    end
  end
  return GG.Where(id)
end

-- ------------------------------------------------------------------ how much better, now
-- worn: true; the gain in points and %, empty slot, the item's score; nil while the game loads it; false: nothing gained / can't be compared
-- (kept while a page is built: the Plan asks for the same items three times. An item the game never sends stops
-- counting as "loading" after a few tries)
local gains, asked = nil, {}
function GG.Gain(id)
  local key = GG.view and GG.view .. id or id
  if gains and gains[key] then return unpack(gains[key], 1, 4) end
  local a, b, c0, pts
  local GV = Q.GearLevel
  local x = GV and GV.On() and GV.Of(id, GG.Role())
  if x then
    a, b, c0, pts = x.worn and "worn" or x.gain > 0 and x.gain or false, x.old > 0 and x.gain / x.old * 100 or 100, x.empty, x.score
  elseif Q.Gear.IsWornID(id) then a = "worn"
  else
    local c = Q.Gear.Compare(id, 60, false, GG.Role(), true)
    if c == nil then
      asked[id] = (asked[id] or 0) + 1
      if asked[id] > 12 then a = false end
    elseif not c or c.gain <= 0 then a = false
    else a, b, c0 = c.gain, c.pct, c.empty or c.zero end
    if c then pts = c.new end
  end
  if gains then gains[key] = { a, b, c0, pts } end
  return a, b, c0, pts
end
-- what you wear in the game's slot: item id, link, equip location (nil: nothing)
local function wornAt(inv)
  local link = GetInventoryItemLink and GetInventoryItemLink("player", inv)
  if not link or Q.Secret(link) then return nil end
  return tonumber(tostring(link):match("item:(%d+)")), link, select(9, Q.GetItemInfo(link))
end
GG.WornAt = wornAt
-- a two-hander or something in each hand: the slots of the way that gains less are left out (as good either way: what
-- you hold now stays; a spec that only fights one way has no list for the other)
local function skipHands(role, pg)
  pg = pg or "pre"
  local two, one = { twohand = true }, { onehand = true, offhand = true }
  if #GG.List(role, "twohand", pg) == 0 then return two end
  if #GG.List(role, "onehand", pg) == 0 then return one end
  local function top(slot)
    for _, e in ipairs(GG.List(role, slot, pg)) do
      local g = not GG.Skip(e[1]) and GG.Gain(e[1])
      if type(g) == "number" then return g end
    end
    return 0
  end
  local a, b = top("twohand"), top("onehand") + top("offhand")
  local _, _, loc = wornAt(16)
  if loc == "INVTYPE_2HWEAPON" then return b > a and two or one end
  return a > b and one or two
end
-- your biggest upgrades before raids, one per slot (two for rings and trinkets), most points first
local TWO = { finger = 2, trinket = 2 }
function GG.Next(most)
  local role, out, loading = GG.Role(), {}, false
  local skip = skipHands(role)
  for _, slot in ipairs(SLOTS) do
    local n = 0
    for _, e in ipairs(skip[slot] and {} or GG.List(role, slot, "pre")) do
      local g, pct, empty = GG.Gain(e[1])
      if type(g) == "number" and GG.Skip(e[1]) then g = false end
      if g == nil then loading = true
      elseif type(g) == "number" and n < (TWO[slot] or 1) then
        n = n + 1
        out[#out + 1] = { id = e[1], star = e[2], slot = slot, gain = g, pct = pct, empty = empty }
      end
    end
  end
  table.sort(out, function(a, b) if a.gain ~= b.gain then return a.gain > b.gain end return a.id < b.id end)
  local l, spent = Q.GearBudget.Spend(out, most or 6)
  return l, loading, spent
end
-- the dungeons that hold upgrades for you: { area, points, items = { id, ... } }, best first (a slot counts once, its best)
function GG.Dungeons(most)
  local role, by, loading = GG.Role(), {}, false
  local skip = skipHands(role)
  for _, slot in ipairs(SLOTS) do
    local best = {}
    for _, e in ipairs(skip[slot] and {} or GG.List(role, slot, "pre")) do
      local g = GG.Gain(e[1])
      if g == nil then loading = true
      elseif type(g) == "number" then
        for _, s in ipairs(GG.Item(e[1]).src) do
          if s[1] == "d" and (s[3] or 0) > 0 and D:Dungeon(s[3]) then
            local b = best[s[3]]
            if not b or g > b[1] then best[s[3]] = { g, e[1] } end
          end
        end
      end
    end
    for area, b in pairs(best) do
      local r = by[area]
      if not r then r = { area = area, points = 0, items = {} }; by[area] = r end
      r.points = r.points + b[1]
      r.items[#r.items + 1] = b[2]
    end
  end
  local out = {}
  for _, r in pairs(by) do out[#out + 1] = r end
  table.sort(out, function(a, b) if a.points ~= b.points then return a.points > b.points end return a.area < b.area end)
  for i = #out, (most or 5) + 1, -1 do out[i] = nil end
  return out, loading
end

-- ------------------------------------------------------------------ the first steps at 60
-- { key, title, text, side, quests = first ones that fit you, done = quests that end it, way }
GG.STEPS = {
  { key = "xizzix", title = "Pix Xizzix in Booty Bay", free = true, way = { 1434, 28.4, 75.8 },
    text = "Every boss of a level 55+ dungeon gives a Tarnished Undermine Real once a day, some last bosses two or three. He sells rings, cloaks, belts, trinkets and relics for them - you can hold 250, so spend them." },
  { key = "set2", title = "Dungeon Set 2", done = { 8995 },      -- ("An Earnest Proposition": one per class, told apart by the bracers it asks for)
    class = { A = { DRUID = 84147, HUNTER = 84148, MAGE = 84149, PALADIN = 84150, PRIEST = 84151, ROGUE = 84152, WARLOCK = 84153,
        WARRIOR = 84154, SHAMAN = 97447 },
      H = { DRUID = 84155, HUNTER = 84156, MAGE = 84157, PRIEST = 84158, ROGUE = 84159, SHAMAN = 84160, WARLOCK = 84161,
        WARRIOR = 84162, PALADIN = 97411 } },
    text = "Your class set, upgraded piece by piece from level 58. You only need the bracers of the first set to start; the last pieces ask for Honored with the Argent Dawn." },
  { key = "ony", title = "Onyxia Attunement", done = { 6502, 6602 }, item = 16309,
    quests = { 4182, 4183, 4184, 4185, 4186, 4223, 4224, 4241, 4242, 4264, 4282, 4322, 6402, 6403, 6501, 6502,
      4903, 4941, 4974, 6566, 6567, 6568, 6569, 6570, 6582, 6583, 6584, 6585, 6601, 6602 },
    text = "A long chain through Blackrock Depths and Blackrock Spire. It ends with the Drakefire Amulet - without it in your bags you can't enter Onyxia's Lair. Barrow Deeps and Hyjal Summit need no such chain." },
  { key = "ubrs", title = "Key to Upper Blackrock Spire", quests = { 4742, 4743 }, done = { 4743 }, item = 12344,
    text = "The Seal of Ascension: three gems from Lower Blackrock Spire bosses, then the flame of Emberstrife in Dustwallow Marsh. One key opens the door for the whole group." },
  { key = "scholo", title = "Key to Scholomance", quests = { 5505, 5511 }, done = { 5505, 5511 }, item = 13704,
    text = "The Skeleton Key, from the Argent Dawn camps in the Plaguelands. One key opens the door for the whole group." },
  { key = "strat", title = "Key to Stratholme's service entrance", item = 12382, area = 2017,
    text = "The Key to the City: Magistrate Barthilas in Stratholme carries it. It opens the back door, straight to the undead side." },
  { key = "dm", title = "Key to Dire Maul", item = 18249, area = 2557,
    text = "The Crescent Key: chase the imp Pusillin through the east wing of Dire Maul. It opens the west and north wings." },
  { key = "brd", title = "Shadowforge Key", quests = { 3802 }, done = { 3802 }, item = 11000,
    text = "Blackrock Depths: Franclorn Forgewright's quest (you talk to him as a ghost). The key opens the inner city, for quicker runs to the last bosses." },
  { key = "elven", title = "Elven Legends", quests = { 7481, 7482 }, done = { 7481, 7482 },
    text = "From Feralas into the library of Dire Maul. Afterwards Lorekeeper Lydros there makes the arcanums, the best head and leg enchants for most specs." },
  { key = "post", title = "Top of the Post", quests = { 93269 }, done = { 93269 },
    text = "From Everlook up into Mount Hyjal. It gives the Hyjal Postal Satchel, a bag with 18 slots, and a clasp that makes you run a little faster." },
  { key = "weekly", title = "In Demand - this week's quest", free = true, way = { 1434, 28.4, 75.8 }, weekly = { 96075, 96076, 96088 },
    text = "Pix Xizzix in Booty Bay asks for something from the last bosses of a few dungeons, once a week, and pays with a satchel worth 10 to 100 gold." },
}
-- in your bags or bank
function GG.Have(item)
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  local ok, n = pcall(f or function() return 0 end, item, true)
  return ok and not Q.Secret(n) and (tonumber(n) or 0) > 0
end
-- the quest of a step you can do next, or is it done
function GG.StepState(s)
  local QS = Q.Quests
  if s.item and GG.Have(s.item) then return "done" end
  if s.weekly then
    for _, id in ipairs(s.weekly) do
      if QS.log[id] then return "log", id end
      if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(id) == true then return "done" end
    end
    return "way"
  end
  for _, id in ipairs(s.done or {}) do if QS.done[id] then return "done" end end
  local list = s.quests or (s.class and { (s.class[side()] or {})[Q.player.class] }) or {}
  local first, begun
  for _, id in ipairs(list) do
    if QS.log[id] then return "log", id end
    if QS.done[id] then begun = true
    elseif not first and QS:Info(id) then first = id end
  end
  if first then return "open", first, begun end
  if begun then return "started" end
  return (s.way or s.area) and "way" or "none"
end

-- ------------------------------------------------------------------ leading you there
-- the route goes to this quest first (a second click keeps it so: Tracker's focus is a switch)
-- a quest that can't be begun yet, nor any before it: its first step instead - an item, a reputation, who gives it (HB.StepFirst)
function GG.Focus(id)
  local go = not Q.Quests.log[id] and Q.Hub and Q.Hub.StepFirst
  if go then
    for q in pairs(P.NeedChain(id) or {}) do
      if Q.Quests.log[q] or Q.Quests:Available(q) and not Q.Attune.StartItem(q) then go = nil; break end
    end
  end
  if go and go(id) then return end
  GG.FocusOnly(id)
end
function GG.FocusOnly(id)
  local S = Q.Party
  if Q.char.focus == id or (S and S.Asks and S.Asks() and S.SyncFocus and S.SyncFocus() == id) then
    Q:Print(L["The route goes there first already."])
    return
  end
  -- (picked here: also what you once took off the route)
  Q.char.skipped[id] = nil
  for q in pairs(P.NeedChain(id) or {}) do Q.char.skipped[q] = nil end
  Q.Tracker:Focus(id)
end
function GG.Dungeon(area)
  P:DungeonMode(area)
  Q:Print(L("Dungeon mode: %s - the route does its quests, then takes you there.", areaName(area) or ""))
  if P.Paused() then Q:Print(L["Your route is paused - press Go on in the guide."]) end
end
-- somebody or something out in the world ("c123", "o123"): the nearest spot; nil: none known
function GG.SpotOf(key)
  return (P.NearestPoint(D:Points(key), function(p) return p.i == 0 or p.i == 1 end))
end
-- the arrow there; false: no spot known
function GG.LeadTo(npc)
  local key = type(npc) == "number" and "c" .. npc or npc
  local p = key and GG.SpotOf(key)
  return p ~= nil and GG.WayTo(p, D:Name(key)) and true or false
end
-- a quest the route doesn't do (one you can repeat, like the Darkmoon Faire's): who gives it, when he's somewhere to go to
function GG.GiverOf(q)
  for _, key in ipairs(D:Givers(q) or {}) do if GG.SpotOf(key) then return key end end
end
function GG.Go(id)
  local r = GG.Item(id)
  local say
  if not Q.Gear.IsWornID(id) and GG.Have(id) then
    if Q.GearLevel.InBags(id) or Q.Gear.IsWornID(id) then Q:Print(L("%s: you have it already - put it on.", GG.Name(id)))
    else Q:Print(GG.Name(id) .. ": " .. L["in your bank"]) end
    return "have"
  end
  -- Reals or a standing first: the farm for it, until you have enough
  if Q.Gear.IsWornID(id) then Q:Print(GG.Name(id) .. ": " .. L["you wear it"]); return "worn" end
  local FM = Q.Farm
  local sold = false
  for _, s in ipairs(r and r.src or {}) do if (s[1] == "v" or s[1] == "r") and GG.Mine(s) then sold = true end end
  if FM and FM.COST[id] then FM.Reals(id); return "reals" end
  if FM and sold then
    local fac, stand = FM.RepOf(id)
    if fac and (FM.ToGo(fac, stand)) > 0 then
      Q:Print(GG.Name(id) .. ": " .. GG.Where(id))
      FM.Rep(fac, stand, id)
      return "rep"
    end
  end
  for _, s in ipairs(r and r.src or {}) do
    local k, a, b = s[1], s[2], s[3]
    if k == "q" and GG.Mine(s) and Q.Quests:Info(a) and not Q.Quests.done[a] then
      GG.Focus(a)
      return "quest"
    elseif k == "q" and GG.Mine(s) and not Q.Quests:Info(a) and GG.LeadTo(GG.GiverOf(a)) then return "way"
    elseif k == "s" then
      for _, st in ipairs(GG.STEPS) do
        local state, q = "none", nil
        if st.key == "set2" then state, q = GG.StepState(st) end
        if q then GG.Focus(q); return "quest" end
      end
    elseif k == "d" and b and b > 0 and D:Dungeon(b) then
      GG.Dungeon(b)
      return "dungeon"
    elseif k == "d" and (a or 0) > 0 and GG.LeadTo(a) then return "way"
    elseif k == "v" and not ((b == 1 and side() == "H") or (b == 2 and side() == "A")) then
      -- (out in the world, not the one inside a battleground)
      local p = GG.SpotOf("c" .. a)
      if p and GG.WayTo(p, D:Name("c" .. a)) then return "vendor" end
    elseif k == "p" then
      local h = GG.PVPHALL[side()]
      Q:Print(GG.Name(id) .. ": " .. GG.SrcText(s))
      if GG.WayTo(h, areaName(h.area) or L["PvP vendors"]) then return "vendor" end
    elseif k == "c" then
      local did = not GG.OwnCraft(id) and GG.CraftGo(id, s)
      if did then return did end
      if not s.own then say = GG.SrcText(s) end
    end
  end
  -- (a world drop: only the auction house has it when you want it)
  local d1 = r and #r.src == 1 and r.src[1]
  if d1 and d1[1] == "d" and (d1[3] or 0) == 0 and GG.Shopping(id, 1) then return "shop" end
  Q:Print(say and (say .. " - " .. L["have it made, or look in the auction house."]) or GG.Where(id))
  return nil
end
-- the arrow to a spot, like /way (auto: it goes on by itself, you didn't press for it; who: a trip of several legs, by name)
function GG.WayTo(p, name, auto, who)
  local m, x, wy = D:MapPos(p)
  return m ~= nil and GG.WayMap(m, x, wy, name, auto, who)
end
function GG.WayMap(m, x, wy, name, auto, who)
  if not (Q.Way and Q.Way.Lead) then return false end
  Q.Way.queue = {}
  return Q.Way.Lead({ m = m, x = x, y = wy, name = name, trip = true, auto = auto or nil, who = who })
end
-- one thing on EyeKneed's shopping list for the auction house, once
function GG.Shopping(id, n)
  local E = _G.EyeKneed
  if not (E and E.Shop and E.Shop.Add) then return false end
  local on = E.Shop.Find and E.Shop.Find(id)
  -- (on it, but not for as many as it takes)
  if type(on) == "table" and E.Shop.SetWant and (tonumber(on.want) or 1) - (tonumber(on.got) or 0) < (n or 1) then
    if not pcall(E.Shop.SetWant, id, (tonumber(on.got) or 0) + n) then return false end
    Q:Print(L("%s x%d is on EyeKneed's shopping list.", GG.Name(id), n))
    return true
  end
  if on then
    Q:Print(L("%s is on EyeKneed's shopping list already.", GG.Name(id)))
    return true
  end
  if not pcall(E.Shop.Add, id, n, true) then return false end
  Q:Print(L("%s x%d is on EyeKneed's shopping list.", GG.Name(id), n))
  return true
end
-- a crafted item's materials on EyeKneed's shopping list: once an item (a second click adds nothing; another item that
-- needs the same thing adds its own)
local shopped = {}
-- (id nil: an enchant - its materials, named by `name`)
-- times: how many of it you want made
function GG.Shop(id, spell, name, times)
  times = math.max(1, math.floor(times or 1))
  local E = _G.EyeKneed
  local rec = D.db and D.db.recipe and D.db.recipe[spell]
  if not (E and E.Shop and E.Shop.Add and rec and type(rec.re) == "table") then return false end
  name = name or GG.Name(id)
  id = id or ("s" .. spell)
  -- (all of it taken off the list since: start afresh)
  if shopped[id] and E.Shop.Find then
    local still
    for item in pairs(rec.re) do local ok, on = pcall(E.Shop.Find, item); if ok and on then still = true end end
    if not still then shopped[id] = nil end
  end
  local had = shopped[id] or 0
  if had >= times then
    Q:Print(L("%s: its materials are on EyeKneed's shopping list already.", name))
    return true
  end
  local n = 0
  for item, count in pairs(rec.re) do
    if type(count) == "number" and count > 0 and pcall(E.Shop.Add, item, count * (times - had), true) then n = n + 1 end
  end
  if n == 0 then return false end
  shopped[id] = times
  Q:Print(L("%s: %d materials put on EyeKneed's shopping list.", name, n))
  return true
end

-- ------------------------------------------------------------------ enchants
-- the best enchant for each slot of a spec (GL.ENCH): { { slot, inventory slot, { { id, spell, item }, ... } }, ... } for what
-- you hold in your hands now, or - with empty hands - for the way the plan goes
local ENCH_ORDER = { { "head", 1 }, { "neck", 2 }, { "back", 15 }, { "chest", 5 }, { "wrist", 9 }, { "hands", 10 }, { "legs", 7 }, { "feet", 8 } }
function GG.Enchants(role)
  local t = (Q.GearWeights.IsPvp(role) and GL.ENCHPVP or GL.ENCH)[listKey(role)]
  local out = {}
  if not t then return out end
  local function add(slot, inv)
    local l = {}
    for a, b, c in (t[slot] or ""):gmatch("(%d+):(%d+):(%d+)") do l[#l + 1] = { tonumber(a), tonumber(b), tonumber(c) } end
    if #l > 0 then out[#out + 1] = { slot, inv, l } end
  end
  for _, e in ipairs(ENCH_ORDER) do add(e[1], e[2]) end
  local id, _, loc = wornAt(16)
  local two = id and loc == "INVTYPE_2HWEAPON"
  if not id then two = skipHands(role).onehand == true end
  add(two and t.twohand and "twohand" or t.onehand and "onehand" or "twohand", 16)
  if not two then
    local oid, _, oloc = wornAt(17)
    if oid then
      add(oloc == "INVTYPE_SHIELD" and "shield" or oloc == "INVTYPE_HOLDABLE" and "held" or "onehand", 17)
    elseif (t.shield or t.held) and not twoOne(role) then add(t.shield and "shield" or "held", 17)
    elseif t.onehand and twoOne(role) then add("onehand", 17) end
  end
  add("ranged", 18)
  return out
end
-- what's on an item: the enchant id in its link (0: none)
function GG.EnchantOn(link) return tonumber(tostring(link or ""):match("item:%d+:(%d*)")) or 0 end
function GG.EnchantName(e)
  if e[3] > 0 then return GG.Name(e[3]) end
  local n = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(e[2])
  return type(n) == "string" and not Q.Secret(n) and n ~= "" and n or GL.ENCHNAME[e[2]] or ("enchant " .. e[1])
end
-- who makes the arcanums: Lorekeeper Lydros (after Elven Legends), Mathredis Firestar for the lesser ones
local ARCANUM = { [18329] = 14368, [18330] = 14368, [18331] = 14368, [11642] = 9836, [11643] = 9836, [11644] = 9836, [11645] = 9836,
  [11646] = 9836, [11647] = 9836, [11648] = 9836, [11649] = 9836, [11622] = 9836 }
function GG.EnchantWhere(e)
  local npc = ARCANUM[e[3]]
  if npc then return npc == 14368 and L["Lorekeeper Lydros in Dire Maul West, for a libram and a few materials (Elven Legends first)"]
    or L["Mathredis Firestar in the Burning Steppes, for a libram and a few materials"] end
  if e[3] > 0 then return L["Made by crafters: you put it on yourself"] end
  return L["From an enchanter"]
end
function GG.GoEnchant(e)
  local npc = ARCANUM[e[3]]
  if npc then
    if npc == 14368 then
      for _, st in ipairs(GG.STEPS) do
        if st.key == "elven" then
          local state, q = GG.StepState(st)
          if state ~= "done" and q then GG.Focus(q); return "quest" end
        end
      end
    end
    Q:Print(("%s: %s"):format(GG.EnchantName(e), GG.EnchantWhere(e)))
    local p = D:Points("c" .. npc)[1]
    if p and GG.WayTo(p, D:Name("c" .. npc)) then return "way" end
    return nil
  end
  if e[3] > 0 then
    if GG.Have(e[3]) then Q:Print(L("%s: you have it already - put it on.", GG.EnchantName(e))); return "have" end
    if GG.Shopping(e[3], 1) then return "shop" end
  elseif GG.Shop(nil, e[2], GG.EnchantName(e)) then return "craft" end
  Q:Print(L("%s: ask an enchanter in the trade chat, and bring the materials.", GG.EnchantName(e)))
  return nil
end

-- ------------------------------------------------------------------ the endgame list: what's done, what's left
-- specs with a weapon in each hand
GG.TWO_ONE = { fury = true, svm = true, assa = true, combat = true, sub = true }
local INV = { head = { 1 }, neck = { 2 }, shoulder = { 3 }, back = { 15 }, chest = { 5 }, wrist = { 9 }, hands = { 10 }, waist = { 6 }, legs = { 7 },
  feet = { 8 }, finger = { 11, 12 }, trinket = { 13, 14 }, onehand = { 16 }, offhand = { 17 }, twohand = { 16 }, ranged = { 18 }, relic = { 18 } }
-- close enough to the best to call the slot done, in %
GG.CLOSE = 5
-- the outfit to work towards before raids, planned as a whole (GearPlan.lua): set bonuses, caps and a healer's mana decide together. Kept
-- until your gear, spec or weights change. nil: nothing to plan with yet
-- (two are kept: within what you want to spend, and as if money were no object)
local planKey, planned = {}, {}
function GG.Outfit(role)
  role = role or GG.Role()
  if not (Q.Gear.Plan and Q.Gear.WornReady()) then return nil, true end
  -- (which crafts are left out, not how many: after a scan it can be another one)
  local n = {}
  for _, slot in ipairs(SLOTS) do for _, e in ipairs(GG.List(role, slot, "pre")) do if GG.Skip(e[1]) and not GG.Have(e[1]) then n[#n + 1] = e[1] end end end
  local key = role .. ":" .. tostring(Q.Gear.ver) .. ":" .. tostring(Q.player.level) .. ":" .. table.concat(n, ",") .. ":" .. Q.GearBudget.Key() .. GG.PvPKey(role)
  local as = Q.GearBudget.On() and "limits" or "free"
  if planned[as] and planKey[as] == key then return planned[as], false end
  local slots, dear = {}, {}
  local function ids(list, slot)
    for _, e in ipairs(GG.List(role, slot, "pre")) do if not dear[e[1]] and (not GG.Skip(e[1]) or GG.Have(e[1])) then list[#list + 1] = e[1] end end
    return list
  end
  -- (over your budget: planned again without the piece that gains least for its money, until it fits)
  local p, loading
  for _ = 1, 20 do
    slots = {}
    for _, slot in ipairs(SLOTS) do
      if slot == "onehand" then
        local l = ids({}, "onehand")
        if #l > 0 then
          if twoOne(role) then l = ids(l, "offhand"); slots[#slots + 1] = { inv = 17, ids = l } end
          slots[#slots + 1] = { inv = 16, ids = l }
        end
      elseif slot == "offhand" then
        if not twoOne(role) and #GG.List(role, "onehand", "pre") > 0 then slots[#slots + 1] = { inv = 17, ids = ids({}, "offhand") } end
      elseif slot ~= "twohand" and slot ~= "relic" then
        for _, inv in ipairs(INV[slot]) do slots[#slots + 1] = { inv = inv, ids = ids({}, slot) } end
      end
    end
    local two = ids({}, "twohand")
    p, loading = Q.Gear.Plan(slots, #two > 0 and two or nil, role)
    local over = p and not loading and Q.GearBudget.Over(p)
    if not over then break end
    dear[over] = true
  end
  if p and not loading then planKey[as], planned[as] = key, p end
  return p, loading
end
-- good enough to raid in (user 2026-12-23: "if the item you have lands in the top 5 choices it can count towards an item on the count but note
-- while you can raid with it, you could have better options"): one of the first five you can get, or worth as much as the fifth
GG.TOP = 5
function GG.InTop(list, id, pts, role)
  local n, last = 0, nil
  for _, e in ipairs(list) do
    if not GG.OwnCraft(e[1]) and n < GG.TOP then
      n = n + 1
      if e[1] == id then return true end
      last = Q.Gear:Score(e[1], role) or last
    end
  end
  return n == GG.TOP and pts ~= nil and last ~= nil and last > 0 and pts >= last
end
-- the slot's rows out of that plan (GG.GearGoals); false: not from there (nothing on its list has stats to count)
local function planRows(out, plan, role, slot, list, inv)
  local star, raid = {}, {}
  for _, e in ipairs(list) do star[e[1]] = e[2] end
  for _, e in ipairs(GG.List(role, slot, "raid")) do raid[e[1]] = true end
  local want, wear, named, rows = {}, {}, {}, {}
  for _, e in ipairs(list) do named[e[1]] = true end
  for _, i in ipairs(inv) do
    if not plan.at[i] then return false end
    want[#want + 1] = { id = plan.at[i], inv = i }
    local id, link = wornAt(i)
    if id then wear[#wear + 1] = { id = id, inv = i, pts = Q.Gear:Score(link, role) or 0 } end
  end
  local role0 = role
  local function fine(id, pts, loss, worth, l) return raid[id] or pts <= 0 and named[id] or loss <= math.max(0.5, worth * GG.CLOSE / 100), GG.InTop(l, id, pts, role0) end
  -- both hands are one choice where you hold them another way than the plan does: a two-hander against a weapon and something in the off
  -- hand, or the other way round
  local mid, mlink, mloc = wornAt(16)
  local held2 = mid ~= nil and mloc == "INVTYPE_2HWEAPON"
  if (slot == "onehand" and held2 and not plan.two) or (slot == "twohand" and mid and not held2 and plan.two) then
    local oid, olink = wornAt(17)
    if held2 then oid = nil end
    local pts = (Q.Gear:Score(mlink, role) or 0) + (oid and Q.Gear:Score(olink, role) or 0)
    local loss = plan.loss(16, mid, oid or false)
    local other = held2 and "twohand" or "onehand"
    for _, e in ipairs(GG.List(role, other, "raid")) do raid[e[1]] = true end
    local ok, top
    if held2 then ok, top = fine(mid, pts, loss, plan.points(16) + plan.points(17), GG.List(role, other, "pre"))
    else
      -- (both hands together against the two-handers of the list: one good weapon alone isn't enough)
      ok, top = loss <= math.max(0.5, plan.points(16) * GG.CLOSE / 100), GG.InTop(GG.List(role, "twohand", "pre"), nil, pts, role)
    end
    local pair = not plan.two and plan.at[17] or nil
    if ok or top then out[#out + 1] = { slot = other, done = true, id = mid, better = not ok and plan.at[16] or nil, pair = not ok and pair or nil, gain = not ok and loss or nil }
    else
      local worth = plan.points(16) + plan.points(17)
      out[#out + 1] = { slot = slot, id = plan.at[16], pair = pair, star = star[plan.at[16]], gain = loss, pct = worth > 0 and loss / worth * 100 or 100, empty = false,
        have = GG.Have(plan.at[16]), plan = true, over = mid }
    end
    return true
  end
  local function done(id, better, gain, i) rows[#rows + 1] = { slot = slot, done = true, id = id, better = better, gain = gain, inv = i } end
  -- (worn and planned: done. Then what you wear is measured against what the plan has instead)
  for k = #wear, 1, -1 do
    for j = #want, 1, -1 do
      if want[j].id == wear[k].id then done(wear[k].id); table.remove(want, j); table.remove(wear, k); break end
    end
  end
  table.sort(wear, function(a, b) if a.pts ~= b.pts then return a.pts > b.pts end return a.id < b.id end)
  for j, x in ipairs(want) do
    local e = wear[j]
    local loss = plan.loss(x.inv, e and e.id)
    local pts = plan.points(x.inv)
    -- (raid gear from the lists, a "Use:" item the guides name, or as good as the plan's within 5%: fine as it is)
    if e and (raid[e.id] or e.pts <= 0 and named[e.id] or loss <= math.max(0.5, pts * GG.CLOSE / 100)) then done(e.id)
    elseif e and GG.InTop(list, e.id, e.pts, role) then done(e.id, x.id, loss, e.inv)
    else
      local now = Q.Gear.Compare(x.id, 60, false, role, true)
      rows[#rows + 1] = { slot = slot, id = x.id, star = star[x.id], gain = loss, pct = pts > 0 and loss / pts * 100 or 100, empty = e == nil, have = GG.Have(x.id),
        now = now and now.gain or nil, plan = true, over = e and e.id, inv = e and e.inv or nil }
    end
  end
  table.sort(rows, function(a, b) if (a.done or false) ~= (b.done or false) then return a.done == true end return (a.gain or 0) > (b.gain or 0) end)
  for _, r in ipairs(rows) do out[#out + 1] = r end
  return true
end
-- a page's slots as rows: { slot, done, id (what you wear when done, else what to get), star, pct, empty, have }
-- done = nothing on the list is more than 5% better than what you wear, or you wear its first pick or (before raids) raid
-- gear from the lists. Items without stats to count (relics, "Use:" trinkets): only when it's one of the list's.
-- pending = the game hasn't sent an item's stats yet: neither done nor left
function GG.GearGoals(role, pg)
  local out, loading = {}, false
  local plan, waiting
  if pg == "pre" then plan, waiting = GG.Outfit(role) end
  if waiting then plan, loading = nil, true end
  local skip = plan and (plan.two and { onehand = true, offhand = true } or plan.at[16] and { twohand = true }) or skipHands(role, pg)
  for _, slot in ipairs(SLOTS) do
    local list = (skip[slot] or slot == "offhand" and twoOne(role)) and {} or GG.List(role, slot, pg)
    if #list > 0 then
      local inv = INV[slot]
      -- (a weapon in each hand: both hands choose from both lists)
      if slot == "onehand" and twoOne(role) then
        inv = { 16, 17 }
        local all, seen = {}, {}
        for _, l in ipairs({ list, GG.List(role, "offhand", pg) }) do for _, e in ipairs(l) do if not seen[e[1]] then seen[e[1]] = true; all[#all + 1] = e end end end
        list = all
      end
      local mid, _, mloc = wornAt(16)
      if plan and slot == "offhand" and mid and mloc == "INVTYPE_2HWEAPON" and not plan.two then -- (told with the main hand)
      elseif not (plan and slot ~= "relic" and planRows(out, plan, role, slot, list, inv)) then
      local named, top, worn, fine, dead = {}, {}, {}, 0, 0
      local good = {}                                   -- (in the top five, with something better to get)
      for _, e in ipairs(list) do named[e[1]] = true end
      for n = 1, #list do if not GG.OwnCraft(list[n][1]) then top[list[n][1]] = true; break end end
      if pg == "pre" then for _, e in ipairs(GG.List(role, slot, "raid")) do named[e[1]], top[e[1]] = true, true end end
      for _, i in ipairs(inv) do
        local id, link = wornAt(i)
        if id then
          worn[#worn + 1] = id
          local pts = Q.Gear:Score(link, role)
          if top[id] or named[id] and pts and pts <= 0 then fine = fine + 1
          elseif pg == "pre" and GG.InTop(list, id, pts, role) then fine = fine + 1; good[id] = true
          elseif pts and pts <= 0 then dead = dead + 1 end          -- (nothing that counts, and not on the list)
        end
      end
      local want, spare, wait = {}, {}, false
      for _, e in ipairs(list) do
        if not GG.Skip(e[1]) then
          local g, pct, empty = GG.Gain(e[1])
          if g == nil then loading, wait = true, true
          elseif g ~= "worn" then
            if type(g) == "number" and (empty or pct > GG.CLOSE) then want[#want + 1] = { id = e[1], star = e[2], gain = g, pct = pct, empty = empty }
            else spare[#spare + 1] = { id = e[1], star = e[2], gain = 0 } end
          end
        end
      end
      table.sort(want, function(a, b) if a.gain ~= b.gain then return a.gain > b.gain end return a.id < b.id end)
      -- (an empty slot isn't done, even where nothing on the list has stats to count: relics, "Use:" trinkets)
      local left = math.min(#inv, math.max(math.min(#inv - fine, #want), #inv - #worn + dead))
      if wait and left < #inv - fine then
        for n = 1, #inv - fine - left do out[#out + 1] = { slot = slot, pending = true, id = list[1][1] } end
      end
      local nDone = #inv - left - (wait and math.max(0, #inv - fine - left) or 0)
      -- (what's fine first)
      table.sort(worn, function(a, b) local x, z = named[a] and 1 or 0, named[b] and 1 or 0; if x ~= z then return x > z end return a < b end)
      local nb = 0
      for n = 1, nDone do
        local b = good[worn[n]] and want[left + nb + 1] or nil
        if b then nb = nb + 1 end
        out[#out + 1] = { slot = slot, done = true, id = worn[n], better = b and b.id or nil, gain = b and b.gain or nil }
      end
      for n = 1, left do
        local w = want[n] or spare[n - #want]
        if w then out[#out + 1] = { slot = slot, id = w.id, star = w.star, pct = w.pct, empty = w.empty, gain = w.gain, have = GG.Have(w.id) } end
      end
      end
    end
  end
  return out, loading
end
-- { slot, done, list, have = another enchant is on it, none = nothing worn there }
function GG.EnchantGoals(role)
  local out = {}
  for _, e in ipairs(GG.Enchants(role)) do
    local id, link = wornAt(e[2])
    local on = id and GG.EnchantOn(link) or 0
    local r = { slot = e[1], inv = e[2], list = e[3], none = not id }
    for _, x in ipairs(e[3]) do if x[1] == on then r.done, r.on = true, x end end
    if not r.done and on > 0 then r.other = true end
    out[#out + 1] = r
  end
  return out
end
-- the whole list in parts: { key, title, rows, done, total, extra }. The percentage is how ready for raids you are: gear before raids,
-- enchants and Onyxia's attunement. Keys, quests, professions and raid gear are on the list, but don't count (user 2026-12-23)
function GG.Endgame()
  local role = GG.Role()
  gains = {}
  -- (counted without your price limits: they change what to get, not how ready you are)
  local B = Q.GearBudget
  local gear, l1 = B.Free(GG.GearGoals, role, "pre")
  local shown = B.On() and GG.GearGoals(role, "pre") or gear
  local raid, l2 = GG.GearGoals(role, "raid")
  local parts = { { key = "gear", title = "Gear before raids", rows = gear }, { key = "ench", title = "Best enchants", rows = GG.EnchantGoals(role) } }
  local steps, access = {}, {}
  for _, s in ipairs(GG.STEPS) do
    local st, id, begun = GG.StepState(s)
    local into = s.key == "ony" and access or steps
    if st ~= "none" then into[#into + 1] = { step = s, state = st, quest = id, begun = begun, done = st == "done", free = s.free } end
  end
  if #access > 0 then parts[#parts + 1] = { key = "access", title = "Raid access", strip = "Onyxia Attunement", rows = access } end
  parts[#parts + 1] = { key = "quests", title = "Keys and quests at 60", rows = steps, extra = true }
  local profs = {}
  for _, p in ipairs(Q.ProfGuide and Q.ProfGuide.Mine() or {}) do profs[#profs + 1] = { line = p[1], skill = p[2], done = p[2] >= 300 } end
  if #profs > 0 then parts[#parts + 1] = { key = "prof", title = "Your professions", rows = profs, extra = true } end
  parts[#parts + 1] = { key = "raid", title = "Raid gear", rows = raid, extra = true }
  local done, total = 0, 0
  for _, p in ipairs(parts) do
    p.done, p.total = 0, 0
    for _, r in ipairs(p.rows) do
      if not r.free then p.total = p.total + 1; if r.done then p.done = p.done + 1 end end
    end
    if p.rows == gear then p.rows = shown end
    if not p.extra then done, total = done + p.done, total + p.total end
  end
  gains = nil
  local out = { parts = parts, done = done, total = total, loading = l1 or l2, pct = total > 0 and math.floor(done / total * 100) or 0 }
  GG.last = out
  return out
end
-- the last count, worked out again when something changed (never in a fight)
local stale, lastRole, countedAt = true, nil, -10
function GG.Progress()
  if not Q.Gear.SpecPicked() then return nil end
  local t = GetTime and GetTime() or 0
  if (not GG.last or lastRole ~= GG.Role() or stale and t - countedAt >= 3) and not (InCombatLockdown and InCombatLockdown()) then
    stale, lastRole, countedAt = false, GG.Role(), t
    GG.Endgame()
    -- (items still loading: counted again in a moment)
    if GG.last.loading then stale = true; Q.Throttle("endgame", 3.5, function() if Q.Guide then Q.Guide:Refresh() end end) end
  end
  return GG.last
end
function GG.Stale() stale = true end

-- ------------------------------------------------------------------ the window
GG.SLOTS, GG.SLOT_NAMES, GG.AreaName = SLOTS, SLOT_NAMES, areaName
-- (a page of the big window compares the same items several times: worked out once while it's painted)
function GG.Hold(on) gains = on and (gains or {}) or nil end
local win
local W, H = 480, 600
local page = "plan"
local rows, nRow = {}, 0
local QUAL = { [2] = "1eff00", [3] = "0070dd", [4] = "a335ee", [5] = "ff8000" }
local function newRow(i)
  local r = CreateFrame("Button", nil, win.body)
  r.hl = T.Glow(r, 0.07)
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(26, 26)
  r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  T.RoundIcon(r.icon)
  r.icon:SetPoint("LEFT", 6, 0)
  r.name = T.Text(r, 12, T.c.text)
  r.name:SetWordWrap(false)
  r.sub = T.Text(r, 10, T.c.dim)
  r.val = T.Text(r, 12, T.c.gold)
  r.val:SetPoint("RIGHT", -8, 0)
  r.val:SetJustifyH("RIGHT")
  r:RegisterForClicks("AnyUp")
  r:SetScript("OnEnter", function(self)
    if self.item then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      Q.GearWhy.Quiet(function() GameTooltip:SetHyperlink("item:" .. self.item) end)
      GameTooltip:AddLine(" ")
      GameTooltip:AddLine(GG.Where(self.item), 0.8, 0.8, 0.8, true)
      if self.star then GameTooltip:AddLine(L["* = class guides or simulator sets pick it for this role too"], T.c.gold[1], T.c.gold[2], T.c.gold[3], true) end
      GameTooltip:AddLine(L["Click: lead me to it (or farm what it costs). Right-click: why it's better. Shift-click: link it."], 0.6, 0.6, 0.6, true)
      GameTooltip:Show()
    elseif self.tip then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      for k, l in ipairs(self.tip) do GameTooltip:AddLine(l, k == 1 and 1 or 0.8, k == 1 and 0.82 or 0.8, k == 1 and 0 or 0.8, true) end
      GameTooltip:Show()
    end
  end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  r:SetScript("OnClick", function(self, btn)
    if self.item then
      if IsShiftKeyDown and IsShiftKeyDown() then
        local link = select(2, Q.GetItemInfo(self.item))
        if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
      elseif btn == "RightButton" then if Q.GearWhy then Q.GearWhy:Show(self.item, GG.Role()) end
      else GG.Go(self.item) end
    elseif self.fn then self.fn() end
  end)
  rows[i] = r
  return r
end
-- one line: kind "head" (a heading), "text" (wrapped), "row" (icon, name, sub, value)
local y = 0
local function line(kind, name, sub, val, icon)
  nRow = nRow + 1
  local r = rows[nRow] or newRow(nRow)
  r.item, r.star, r.tip, r.fn = nil, nil, nil, nil
  r:ClearAllPoints()
  r:SetPoint("TOPLEFT", 0, -y)
  r:SetPoint("TOPRIGHT", 0, -y)
  r.icon:SetShown(icon ~= nil)
  if icon then T.Pic(r.icon, icon, 26) end
  r.name:ClearAllPoints(); r.sub:ClearAllPoints()
  local left = icon and 40 or 8
  local h
  r.name:SetWordWrap(kind == "text")
  r.sub:SetWordWrap(false)
  r.val:SetText(val or "")
  r.sub:SetText(sub or "")
  r.name:SetText(name)
  if kind == "row" then
    h = 34
    r.name:SetPoint("TOPLEFT", left, -4); r.name:SetPoint("TOPRIGHT", r, "TOPRIGHT", -92, -4)
    r.sub:SetPoint("BOTTOMLEFT", left, 4); r.sub:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -92, 4)
    r.name:SetTextColor(T.c.text[1], T.c.text[2], T.c.text[3])
  elseif kind == "head" then
    h = 24
    r.name:SetPoint("BOTTOMLEFT", 6, 4); r.name:SetPoint("BOTTOMRIGHT", -6, 4)
    r.name:SetTextColor(T.c.gold[1], T.c.gold[2], T.c.gold[3])
  else
    r.name:SetPoint("TOPLEFT", left, -3)
    r.name:SetWidth(W - 40)
    r.name:SetTextColor(T.c.dim[1], T.c.dim[2], T.c.dim[3])
    h = math.max(16, (r.name:GetStringHeight() or 12) + 6)
  end
  r:EnableMouse(kind == "row")
  r:SetHeight(h)
  r:Show()
  y = y + h
  return r
end
local function itemRow(id, star, showSlot)
  local name, link, q = Q.GetItemInfo(id)
  if not name and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
  local rec = D:Item(id)
  q = q or (rec and rec[2]) or 3
  local g = GG.Gain(id)
  local val = ""
  if g == "worn" then val = Q.Color(T.HEX.good, L["you wear it"])
  elseif g == nil then val = "..."
  elseif g then val = "|cff7fdc5a" .. Q.Gear.Num(g, true) .. "|r" end
  local r = line("row", ("|cff%s%s|r%s"):format(QUAL[q] or "ffffff", name or GG.Name(id), star and "  |cffffd100*|r" or ""),
    (showSlot and (L[SLOT_NAMES[showSlot]] .. "  -  ") or "") .. GG.Where(id), val, C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or "Interface\\Icons\\INV_Misc_QuestionMark")
  r.item, r.star = id, star
  return g == nil
end

local function countsText(role)
  -- the stats worth most for a typical amount on an item, and the caps
  local w = Q.Gear:Weights(role)
  local typical = { STR = 20, AGI = 20, STA = 20, INT = 20, SPI = 15, AP = 40, RAP = 40, SP = 25, HEAL = 45, CRIT = 1, HIT = 1, HASTE = 10,
    EXP = 1, MP5 = 6, DEF = 8, DODGE = 1, PARRY = 1, BLOCKPCT = 2, BLOCK = 20, ARMOR = 100 }
  local t = {}
  for k, n in pairs(typical) do if (w[k] or 0) > 0 then t[#t + 1] = { k, w[k] * n } end end
  table.sort(t, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
  local names = {}
  for i = 1, math.min(5, #t) do names[i] = L[Q.Gear.STAT_NAMES[t[i][1]] or t[i][1]] end
  return table.concat(names, ", ")
end
GG.CountsText = countsText
-- one row of a part of the endgame list
local function check(done) return done and "Interface\\RaidFrame\\ReadyCheck-Ready" or nil end
local function goalRow(key, g)
  if key == "gear" or key == "raid" then
    if g.done then
      local r = line("row", Q.Color(T.HEX.good, L[SLOT_NAMES[g.slot]]) .. "  " .. GG.Name(g.id), nil, Q.Color(T.HEX.good, L["done"]), check(true))
      r.item = g.id
      r.sub:SetText(g.better and L("Good enough for raids. Better: %s", GG.Name(g.better) .. (g.pair and " + " .. GG.Name(g.pair) or "") .. " - " .. GG.Where(g.better)) or L["As good as the list, or on it"])
    else
      itemRow(g.id, g.star, g.slot)
      if g.have then rows[nRow].val:SetText(Q.Color(T.HEX.gold, L["in your bags"])) end
    end
  elseif key == "ench" then
    local e = g.on or g.list[1]
    local r = line("row", (g.done and Q.Color(T.HEX.good, L[GG.ENCH_NAMES[g.slot]]) or L[GG.ENCH_NAMES[g.slot]]) .. "  " .. GG.EnchantName(e),
      g.done and "" or (g.none and L["Nothing worn there yet"] or g.other and L["Another enchant is on it"] or GG.EnchantWhere(e)),
      g.done and Q.Color(T.HEX.good, L["done"]) or "", check(g.done) or (e[3] > 0 and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(e[3])) or "Interface\\Icons\\Spell_Holy_GreaterHeal")
    r.tip = { GG.EnchantName(e), GG.EnchantWhere(e) }
    for k = 2, #g.list do r.tip[#r.tip + 1] = L("As good: %s", GG.EnchantName(g.list[k])) end
    if not g.done then r.tip[#r.tip + 1] = L["Click: lead me to it, or put what it takes on EyeKneed's shopping list"]; r.fn = function() GG.GoEnchant(g.list[1]) end end
  elseif key == "quests" or key == "access" then
    local s, id = g.step, g.quest
    local val = g.done and Q.Color(T.HEX.good, L["done"]) or (g.state == "log" or g.state == "started" or g.begun) and Q.Color(T.HEX.gold, L["started"]) or ""
    local r = line("row", L[s.title], L[s.text], val, check(g.done) or "Interface\\Icons\\INV_Misc_Note_02")
    r.tip = { L[s.title], L[s.text], g.done and L["done"] or id and L["Click: the route goes there first"] or s.way and L["Click: the arrow leads you there"] or s.area and L["Click: dungeon mode for it"] or nil }
    r.fn = function() GG.GoStep(g) end
  elseif key == "prof" then
    local r = line("row", L[Q.ProfGuide.NAME[g.line]], g.done and "" or L["Click: the profession guide, step by step"], g.done and Q.Color(T.HEX.good, L["done"]) or (g.skill .. " / 300"),
      check(g.done) or "Interface\\Icons\\INV_Misc_Book_09")
    r.tip = { L[Q.ProfGuide.NAME[g.line]] }
    r.fn = function() Q.ProfGuide.Show(g.line) end
  end
end
-- a click on a quest or key of the list: its next quest, the spot, or its dungeon
function GG.GoStep(g)
  local s, id = g.step, g.quest
  if g.done then return end
  if (g.state == "open" or g.state == "log") and id then GG.Focus(id)
  elseif s.way then GG.WayMap(s.way[1], s.way[2] / 100, s.way[3] / 100, L[s.title])
  elseif s.area then GG.Dungeon(s.area) end
end
GG.ENCH_NAMES = { head = "Head", neck = "Neck", back = "Back", chest = "Chest", wrist = "Wrists", hands = "Hands", legs = "Legs", feet = "Feet",
  twohand = "Two-handed weapons", onehand = "One-handed weapons", held = "Off hand", shield = "Shield", ranged = "Ranged" }
-- which spec? (asked when you haven't picked one, and by the spec button)
function GG.Specs()
  line("text", L["Which spec do you play? Gear, enchants and stat weights are all worked out for it. You can change it here at any time."])
  for _, key in ipairs(Q.Gear.ROLES[Q.player.class] or {}) do
    local mine = Q.prefs.role == key
    local r = line("row", L[Q.Gear.RoleName(key)], L("Best stats on gear: %s.", countsText(key)), mine and Q.Color(T.HEX.good, L["your spec"]) or "",
      check(mine) or "Interface\\Icons\\INV_Misc_Book_11")
    r.tip = { L[Q.Gear.RoleName(key)], L["Click: this is my spec"] }
    r.fn = function() GG.role = nil; GG.picking = nil; Q.Gear.PickSpec(key); GG.Page("plan") end
  end
end
-- what the PvP page is about, for a spec
function GG.PvpText(role)
  local cap = Q.GearWeights.HitCap(Q.player.class, role, 60)
  local t = L["Honor gear side by side with what dungeons, quests, crafting and reputations give, ranked for fighting players. Get the insignia first, it frees you from a stun. * = PvP or class guides name it."]
  if cap > 0 then t = t .. " " .. L("Against players hit from gear counts up to %d%%.", cap) end
  if Q.Gear.CustomWeights((role:gsub("@pvp$", ""))) then t = t .. " " .. L["Your own stat weights are for dungeons and raids, they don't count here."] end
  return t
end
function GG.Build()
  GG.AsPvP(page == "pvp" and Q.Gear.SpecPicked() and not GG.picking, GG.Build1)
end
function GG.Build1()
  nRow, y = 0, 0
  gains = {}
  local role = GG.Role()
  local loading = false
  local e
  if GG.picking or not Q.Gear.SpecPicked() then
    GG.Specs()
  elseif page == "plan" then
    e = GG.Endgame()
    stale, lastRole = e.loading, role
    gains = {}
    loading = e.loading
    line("text", L("Best stats on gear: %s.", countsText(role)))
    local cap = Q.GearWeights.HitCap(Q.player.class, role, 60)
    if cap > 0 then line("text", L("Against raid bosses hit from gear counts in full up to %d%%; get it from the pieces you'd wear anyway.", cap)) end
    if Q.Gear.CustomWeights(role) then
      local r = line("row", L["You use stat weights of your own for this spec"], L["Click: back to the ones worked out for it"], "", "Interface\\Icons\\INV_Misc_Note_02")
      r.fn = function() Q.Gear.ResetWeights(role); GG.Refresh() end
    end
    line("head", L["Best next steps"])
    local list, l1 = GG.Next(4)
    for _, x in ipairs(list) do if itemRow(x.id, x.star, x.slot) then loading = true end end
    if #list == 0 then line("text", l1 and L["Loading items..."] or L["Nothing on the list beats what you wear - time for raids."]) end
    local dl, l2 = GG.Dungeons(3)
    loading = loading or l1 or l2
    for _, d in ipairs(dl) do
      local names = {}
      for k = 1, math.min(3, #d.items) do names[k] = GG.Name(d.items[k]) end
      local r = line("row", areaName(d.area) or "?", L("%d upgrades: %s", #d.items, table.concat(names, ", ")), "", Q.MEDIA .. "p_portal")
      r.tip = { areaName(d.area) or "?" }
      for _, id in ipairs(d.items) do r.tip[#r.tip + 1] = GG.Name(id) .. " - " .. GG.Where(id) end
      r.tip[#r.tip + 1] = L["Click: dungeon mode for it"]
      r.fn = function() GG.Dungeon(d.area) end
    end
    local fold = Q.char.gearFold
    if type(fold) ~= "table" then fold = { raid = true }; Q.char.gearFold = fold end
    for _, p in ipairs(e.parts) do
      local r = line("head", (fold[p.key] and "+  " or "-  ") .. L[p.title] .. Q.Color(p.done == p.total and T.HEX.good or T.HEX.dim, ("   %d / %d"):format(p.done, p.total)))
      r:EnableMouse(true)
      r.fn = function() fold[p.key] = not fold[p.key] or nil; GG.Refresh() end
      if not fold[p.key] and p.extra then line("text", L["Good to have - doesn't count towards being ready for raids."]) end
      -- (what's left first, then what's done)
      if not fold[p.key] then
        for _, want in ipairs({ false, true }) do
          for _, g in ipairs(p.rows) do if (g.done == true) == want then goalRow(p.key, g) end end
        end
      end
    end
  else
    line("text", page == "raid" and L["What the open raids drop: Barrow Deeps (10 players), Hyjal Summit (20) and Onyxia's Lair (40)."]
      or page == "pvp" and GG.PvpText(role)
      or L["Dungeons, quests, crafting, reputations and vendors - everything you can get without a raid. Best first for your role; * = class guides or simulator sets pick it too."])
    for _, slot in ipairs(SLOTS) do
      local l = GG.List(role, slot, page)
      if #l > 0 then
        line("head", L[SLOT_NAMES[slot]])
        local left, dear = 0, 0
        for _, e in ipairs(l) do
          if GG.OwnCraft(e[1]) then left = left + 1 elseif GG.Skip(e[1]) then dear = dear + 1 elseif itemRow(e[1], e[2]) then loading = true end
        end
        if left > 0 then line("text", GG.LeftText(left)) end
        if dear > 0 then line("text", Q.GearBudget.DearText(dear)) end
      end
    end
    if page == "pvp" then
      line("head", L["PvP enchants"])
      for _, g in ipairs(GG.EnchantGoals(role)) do goalRow("ench", g) end
    end
  end
  for i = nRow + 1, #rows do rows[i]:Hide() end
  win.body:SetHeight(math.max(1, y))
  local pr = e or GG.last
  win.prog:SetShown(pr ~= nil and Q.Gear.SpecPicked())
  if pr then
    win.prog:SetValue(pr.total > 0 and pr.done / pr.total or 0)
    win.prog.text:SetText(L("Ready for raids: %d%% - %d of %d done", pr.pct, pr.done, pr.total))
  end
  GG.loading = loading
  gains = nil
end
function GG.Refresh()
  if not (win and win:IsShown()) then return end
  GG.Build()
  win.role:SetText(not Q.Gear.SpecPicked() and "Pick your spec" or L[Q.Gear.RoleName(GG.Role())])
  for _, b in ipairs(win.tabs) do b.label:SetTextColor(unpack(b.key == page and T.c.gold or T.c.dim)) end
end
function GG.Page(key)
  page = key
  if Q.Hub then Q.Hub.St("gear").tab = key end
  GG.picking = nil
  if win then win.scroll:SetVerticalScroll(0) end
  GG.Refresh()
end
function GG.Show()
  -- (before 60 the guide is the big window's page, also with the guides in windows of their own: those hold the lists for 60)
  if Q.Hub and (Q.Hub.Take("gear") or Q.GearLevel.On() and Q.Hub.BY.gear and (Q.Hub.Show("gear") or true)) then return end
  if not win then
    win = T.Window("QuesticusGearGuide", W, H, "Gear guide", nil)
    win.tabs = {}
    local x = 10
    for i, p in ipairs(PAGES) do
      local b = T.Button(win, p[2], 78, 22)
      b.key = p[1]
      b:SetPoint("TOPLEFT", x, -32)
      b:SetScript("OnClick", function() GG.Page(p[1]) end)
      win.tabs[i] = b
      x = x + 82
    end
    win.role = T.Button(win, "", 120, 22)
    win.role:SetPoint("TOPRIGHT", -10, -32)
    win.role.tip = "The spec everything here is for - click to pick another."
    win.role:SetScript("OnClick", function()
      GG.picking = not GG.picking or nil
      win.scroll:SetVerticalScroll(0)
      GG.Refresh()
    end)
    win.prog = T.Bar(win, W - 20, 16)
    win.prog:SetPoint("TOPLEFT", 10, -60)
    win.prog.text = T.Text(win.prog, 11, T.c.text)
    win.prog.text:SetPoint("CENTER")
    win.scroll = CreateFrame("ScrollFrame", nil, win)
    win.scroll:SetPoint("TOPLEFT", 8, -82)
    win.scroll:SetPoint("BOTTOMRIGHT", -8, 10)
    win.body = CreateFrame("Frame", nil, win.scroll)
    win.body:SetSize(W - 16, 1)
    win.scroll:SetScrollChild(win.body)
    T.Scrolls(win.scroll, win.body, 60)
  end
  if Q.Bosses and Q.Bosses.Front then Q.Bosses.Front(win) else win:Show() end
  GG.Refresh()
end
function GG.Toggle()
  if Q.Hub and Q.Hub.Flip("gear") then return end
  if Q.Hub and Q.GearLevel.On() and Q.Hub.Shown("gear") then Q.Hub.Hide() return end
  if win and win:IsShown() then win:Hide() else GG.Show() end
end
-- items load one by one: redrawn once a second while any are missing; new gear, a new role: at once
local function again() Q.Throttle("gearguide", 1, GG.Refresh) end
-- (an item the plan was made without is there after all)
Q:On("GET_ITEM_INFO_RECEIVED", function(id)
  local waits = false
  for _, p in pairs(planned) do if p.missing and (type(id) ~= "number" or p.missing[id]) then waits = true end end
  if not waits then return end
  Q.Throttle("replanned", 2, function() planned = {}; GG.Stale(); GG.Refresh(); if Q.Hub and Q.Hub.Shown() then Q.Hub.Refresh() end end)
end)
Q:On("GET_ITEM_INFO_RECEIVED", function() if GG.loading then again() end end)
for _, ev in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "QC_QUESTS_CHANGED", "QC_PREFS_CHANGED", "SKILL_LINES_CHANGED", "BAG_UPDATE_DELAYED" }) do
  Q:On(ev, function() stale = true end)
end
Q:On("PLAYER_EQUIPMENT_CHANGED", function() if win and win:IsShown() then again() end end)
Q:On("QC_QUESTS_CHANGED", function() if win and win:IsShown() then again() end end)
Q:On("QC_PREFS_CHANGED", function() GG.role = nil; if win and win:IsShown() then again() end end)
Q:Command("bis", "the gear guide: what to wear at level 60 for your spec, what's left to do, and how to get it", function() GG.Toggle() end)
