-- Class quests: who can take them, which of two starts is yours, and what they teach.
-- User 2027-01-01 (troll warlock): "it sent me to orgrimmar then tried taking me back to undercity to do halgars summons but I needed
-- gan'ruls summons as a troll ... I don't see the void walk as a reward for any of these quests".
-- Compared for every class and race: ForeverDB, the original game's data, AllTheThings' and Wowhead's WoW: Forever pages (2027-01-01).
local Q = Questicus
local D = Q.Data

-- ------------------------------------------------------------------ races and classes ForeverDB has wrong
-- [quest] = { what ForeverDB says now, what is right }: used only as long as ForeverDB still says the wrong thing
local HU, OR, DW, NE, UN, TA, GN, TR, SA, SH = 1, 2, 4, 8, 16, 32, 64, 128, 2 ^ 32, 2 ^ 33      -- (SA, SH: the Skyborne of the Alliance, of the Horde)
local HORDE = OR + UN + TA + TR + SH
local RACES, CLASSES = {}, {}
local function races(was, is, ...) for _, q in ipairs({ ... }) do RACES[q] = { was, is } end end
-- warlocks: both voidwalker chains belong to orcs, undead and trolls (ForeverDB: one to orcs, one to undead, none to trolls)
races(OR, OR + UN + TR, 1501, 1504)
races(UN, OR + UN + TR, 1471, 1473)
-- druids: Aquatic Form and Cure Poison are the Skyborne's too
races(NE, NE + SA, 26, 29, 5061, 6125)
races(TA, TA + SH, 27, 28, 30, 31, 6126, 6127, 6128, 6129, 6130)
-- shamans: the Mulgore Call of Earth is the orcs' and tauren's, the Barrens' Call of Fire not the Skyborne's (they have their own)
races(HORDE, OR + TA, 1519, 1520, 1521)
races(HORDE, OR + TA + TR, 1522, 1523, 1524, 1525, 1526, 1527, 2983, 2984)
races(HORDE, SH, 96136)
-- ... and Bath'rah has his level 50 chain for the dwarves as well
races(HORDE, HORDE + DW, 8411, 8412, 8413)
-- hunters: Josephine Carson in Elwynn teaches the humans (dwarves, night elves and Skyborne have their own trainer's chain)
races(HU + DW + NE + GN + SA, HU, 94792, 94863, 94864, 94793)
-- mages: new orc and Skyborne mages had the middle of a chain without its end
races(UN + TR, OR + UN + TR, 1881, 1882, 1945, 1946, 1959, 1962)
races(HU + GN, HU + GN + SA, 1941, 1942)
-- Dungeon Set 2: Bodley gives each class its own components
local function classes(is, ...) for _, q in ipairs({ ... }) do CLASSES[q] = { 0, is } end end
local WAR, PAL, HUN, ROG, PRI, SHA, MAG, LOC, DRU = 1, 2, 4, 8, 16, 64, 128, 256, 1024
classes(WAR + MAG, 8962, 8966)
classes(DRU + LOC, 8963, 8967)
classes(HUN + ROG, 8964, 8968)
classes(PAL + PRI + SHA, 8965, 8969)
classes(WAR + ROG, 8985)
classes(DRU + PAL + SHA, 8986)
classes(MAG + PRI, 8987)
classes(HUN + LOC, 8988)
-- ForeverDB's row with what is wrong in it put right
local fixed = {}
function D.Right(id, x)
  local r, c = RACES[id], CLASSES[id]
  if not r and not c then return x end
  local f = fixed[id]
  if f and f.of == x then return f.row end
  local row = x
  if r and (x[1] or 0) == r[1] or c and (x[2] or 0) == c[1] then
    row = {}
    for k, v in pairs(x) do row[k] = v end
    if r and (x[1] or 0) == r[1] then row[1] = r[2] end
    if c and (x[2] or 0) == c[1] then row[2] = c[2] end
  end
  fixed[id] = { of = x, row = row }
  return row
end

-- ------------------------------------------------------------------ the same lesson in two cities
-- Two chains teach the same and one is enough: the one of your own people, unless you have begun the other.
-- { { home = races, lead = quests that only send you there, own = the chain }, { ... } }
local WAYS = {
  { { home = UN, lead = { 1478 }, own = { 1473, 1471 } }, { home = OR + TR, lead = { 1506 }, own = { 1501, 1504 } } },                -- Summon Voidwalker: Undercity, Orgrimmar
  { { home = UN, lead = {}, own = { 1470 } }, { home = OR + TR, lead = {}, own = { 1485, 1499 } } },                                  -- Summon Imp: Deathknell, Valley of Trials
  { { home = HU, lead = {}, own = { 1598 } }, { home = GN, lead = {}, own = { 1599 } } },                                             -- Summon Imp: Northshire, Coldridge Valley
  { { home = UN, lead = {}, own = { 1472, 1476, 1474, 65593, 65597 } },                                                               -- Summon Succubus and Incubus: Undercity, Orgrimmar
    { home = OR + TR, lead = {}, own = { 1507, 1508, 1509, 1510, 1511, 1512, 1513, 1515, 65601, 65604, 65610 } } },
  { { home = HU + SA, lead = { 1860 }, own = { 1861 } }, { home = GN, lead = { 1879 }, own = { 1880 } } },                            -- mages at 10: Stormwind, Ironforge
  { { home = SH, lead = {}, own = { 96136 } }, { home = OR + TA + TR, lead = {}, own = { 1531, 1532 } } },                            -- Call of Air: the Skyborne's own
  { { home = UN, lead = {}, own = { 2378 } }, { home = OR + TR + SH, lead = {}, own = { 2380 } } },                                   -- rogues at 16: Undercity, Durotar
  { { home = TA, lead = {}, own = { 1519, 1520, 1521 } }, { home = OR + TR + SH, lead = {}, own = { 1516, 1517, 1518 } } },           -- Call of Earth: Mulgore, Durotar
  { { home = UN, lead = { 1881 }, own = { 1882 } }, { home = OR + TR, lead = { 1883 }, own = { 1884 } } },                            -- mages at 10: Undercity, Orgrimmar
}
local WAY = {}                     -- [quest] = { its way, the other one }
for _, w in ipairs(WAYS) do
  for k = 1, 2 do for _, l in ipairs({ w[k].lead, w[k].own }) do for _, q in ipairs(l) do WAY[q] = { w[k], w[3 - k] } end end end
end
local function begun(w)
  local QS = Q.Quests
  for _, q in ipairs(w.own) do if QS.done[q] or QS.log[q] then return true end end
  return false
end
-- is quest `id` on the way that is yours? (any quest that has no second way: yes)
function D.MyWay(id)
  local w = WAY[id]
  if not w then return true end
  if begun(w[1]) then return true end
  return not begun(w[2]) and Q.Quests.RaceOK(w[1].home, Q.player.race, Q.player.faction)
end
function D.TwoWays(id) return WAY[id] ~= nil end
-- which ways are begun, as a word (what was worked out with another answer is out of date)
function D.WaysKey()
  local t = {}
  for i, w in ipairs(WAYS) do t[i] = (begun(w[1]) and "1" or "0") .. (begun(w[2]) and "1" or "0") end
  return table.concat(t)
end

-- ------------------------------------------------------------------ what a quest teaches
-- The game itself says it once it has the quest loaded (that always wins); this is for the moment before. Only what AllTheThings or
-- Wowhead list for WoW: Forever: [quest] = { spells }
local TEACH = {}
local function teach(spells, ...) for _, q in ipairs({ ... }) do TEACH[q] = spells end end
teach({ 688 }, 1470, 1485, 1598, 1599)                            -- Summon Imp
teach({ 697 }, 1471, 1504, 1689)                                  -- Summon Voidwalker
teach({ 712 }, 1474, 1513, 1739)                                  -- Summon Succubus
teach({ 713 }, 65597, 65603, 65604)                               -- Summon Incubus
teach({ 691 }, 1795)                                              -- Summon Felhunter
teach({ 1122 }, 7603)                                             -- Inferno
teach({ 71, 7386, 355 }, 1665)                                    -- Defensive Stance, Sunder Armor, Taunt
teach({ 71, 355 }, 1683)
teach({ 2458 }, 1719)                                             -- Berserker Stance
teach({ 5502 }, 1652)                                             -- Sense Undead
teach({ 883, 2641, 1515 }, 6082, 6086, 6088, 6102)                -- Call, Dismiss and Tame Beast
teach({ 6991, 982 }, 6081, 6089, 6103)                            -- Feed and Revive Pet
teach({ 2842, 8681 }, 2359, 2480)                                 -- Poisons
teach({ 1277370 }, 94773, 94775, 94777, 94778)                    -- Divine Grace
teach({ 1277455 }, 94817, 94821, 94822, 94823, 94825, 94826)      -- Confounding Flash
teach({ 1277462 }, 94818, 94819, 94820)                           -- Contingency Plan
teach({ 6346 }, 5641, 5645, 5647)                                 -- Fear Ward
teach({ 8071 }, 1518, 1521)                                       -- Stoneskin Totem
teach({ 3599 }, 1527)                                             -- Searing Totem
teach({ 5394 }, 96)                                               -- Healing Stream Totem
teach({ 10140 }, 7463)                                            -- Conjure Water
teach({ 5487 }, 6001, 6002)                                       -- Bear Form
teach({ 8946 }, 6125, 6130)                                       -- Cure Poison
teach({ 1066 }, 31, 5061)                                         -- Aquatic Form
D.TEACH = TEACH
local asked, heard = {}, {}
-- ask the game for quests it may not have loaded yet (each once)
function D.AskQuests(ids)
  local ask = C_QuestLog and C_QuestLog.RequestLoadQuestByID
  if not ask then return end
  for _, q in ipairs(ids) do if not asked[q] then asked[q] = true; pcall(ask, q) end end
end
Q:On("QUEST_DATA_LOAD_RESULT", function(id, ok)
  if type(id) ~= "number" or Q.Secret(id) or not asked[id] then return end
  if ok then heard[id] = nil; Q:Send("QC_QUEST_LOADED", id) end
end)
-- the spells a quest teaches: { { id, name, icon } ... }
function D.Teaches(id)
  if heard[id] then return heard[id] end
  local I, out, seen = C_QuestInfoSystem, {}, {}
  local function add(s)
    if type(s) ~= "number" or Q.Secret(s) then return end
    local ok, si = pcall(C_Spell and C_Spell.GetSpellInfo or function() end, s)
    if ok and type(si) == "table" and type(si.name) == "string" and not Q.Secret(si.name) and si.name ~= "" and not seen[si.name] then
      seen[si.name] = true
      out[#out + 1] = { id = s, name = si.name, icon = si.iconID }
    end
  end
  local ok, sp = pcall(I and I.GetQuestRewardSpells or function() end, id)
  for _, s in ipairs(ok and type(sp) == "table" and sp or {}) do add(s) end
  if #out > 0 then heard[id] = out return out end
  -- (ForeverDB has them too since 2027-01-02: for the quests the list above doesn't know)
  for _, s in ipairs(TEACH[id] or D.db and D.db.qspell and D.db.qspell[id] or {}) do add(s) end
  return out
end
