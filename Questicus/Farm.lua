-- Questicus farms: Tarnished Undermine Reals and reputation (user 2026-12-22: "items that require reals ... should route you to
-- a list of all dungeons that drop them and create a check list of each boss kill for the day, resetting daily, guiding them
-- to farming the reals for that item, in the route planner at the top show total needed, how much the item costs, show the
-- item, and how many days it will take farming every boss possible"; "if that is a rep vendor how much rep required should
-- be included and how to get it with a farm rep button").
-- While a farm is on (Q.char.farm) and no other mode or focus is, its places are the route: the dungeons with Reals left
-- today, or where the reputation comes from. A strip at the top of the guide shows what it's for and how far you are.
local Q = Questicus
local L = Q.L
local T = Q.T
local D = Q.Data
local P = Q.Planner
local FM = {}
Q.Farm = FM

local floor, max, min, ceil = math.floor, math.max, math.min, math.ceil
local function side() local f = Q.player.faction; return (f == "H" or f == "Horde") and "H" or "A" end

-- ------------------------------------------------------------------ Reals: what they buy, who drops them
FM.REAL = 226404
FM.TRADER = 227853                       -- Pix Xizzix, Booty Bay
-- prices in Reals (Pix Xizzix' list, December 2026)
FM.COST = {}
for price, ids in pairs({
  [125] = { 272437, 272438, 272439, 272440 },
  [100] = { 272393, 272394, 272395, 272396, 272397, 272398, 272399, 272401, 272402, 272403, 272404, 272405, 272410 },
  [75] = { 272406, 272407, 272408, 272409, 272411, 272413, 272414, 272415 },
  [50] = { 272427, 272428, 272429, 272430, 272431, 272432, 272433, 272434, 272435, 272436 },
}) do for _, id in ipairs(ids) do FM.COST[id] = price end end
-- every boss gives one a day, a few give three. "sure" = ForeverDB or published clears say so; the others say "?" and don't
-- count in the totals until one has been seen (Q.db.reals, learned from your own loot)
FM.DUNGEONS = {
  { key = "scholo", area = 2057, title = "Scholomance", bosses = { 10506, 10503, 11622, 10433, 10432, 10508, 10505, 11261, 10504, 10502, 10901, 10507, 1853 } },
  { key = "strat_l", area = 2017, title = "Stratholme", part = "living side", bosses = { 10558, 10516, 10808, 11032, 10997, 10811, 10812 }, },
  { key = "strat_u", area = 2017, title = "Stratholme", part = "undead side", bosses = { 10436, 10437, 10438, 10435, 10439, 10440 }, many = { [10440] = 2 } },
  { key = "brd", area = 1584, title = "Blackrock Depths", bosses = { 9017, 9056, 9016, 9033, 8983, 9537, 9502, 9156, 9938, 9019 }, many = { [9019] = 2 } },
  { key = "lbrs", area = 1583, title = "Lower Blackrock Spire", bosses = { 9196, 9236, 9237, 10596, 10220, 10268, 10584, 9568 }, many = { [9568] = 3 }, unsure = { [10596] = true } },
  { key = "ubrs", area = 1583, title = "Upper Blackrock Spire", bosses = { 9816, 10264, 10899, 10429, 10430, 10363 }, many = { [10363] = 3 }, unsure = { [10264] = true, [10899] = true } },
  { key = "dme", area = 2557, title = "Dire Maul", part = "East", bosses = { 14354, 14327, 13280, 11490, 11492 } },
  { key = "dmw", area = 2557, title = "Dire Maul", part = "West", bosses = { 11489, 11488, 11487, 11496, 11486 } },
  { key = "dmn", area = 2557, title = "Dire Maul", part = "North", bosses = { 14326, 14322, 14321, 14323, 14325, 14324, 11501 }, many = { [11501] = 3 },
    unsure = { [14326] = true, [14322] = true, [14321] = true, [14323] = true, [14325] = true, [14324] = true } },
  { key = "blackmaw", area = 16554, title = "Blackmaw Hold", bosses = { 247206, 247198, 247195, 247207, 247209, 247231, 247234 } },
  { key = "shaper", area = 16667, title = "The Shaper's Terrace", bosses = { 253201, 261813, 261812, 262127, 261809, 272561 } },
  { key = "temple", area = 1477, title = "The Temple of Atal'Hakkar", bosses = { 5721, 5720, 5719, 5722, 5710, 5709 },
    unsure = { [5721] = true, [5720] = true, [5719] = true, [5722] = true, [5710] = true, [5709] = true } },
}
local bossOf, byName = {}, {}
local ALIAS = { [10813] = 10812 }          -- Balnazzar: what Grand Crusader Dathrohan turns into
for _, d in ipairs(FM.DUNGEONS) do for _, npc in ipairs(d.bosses) do bossOf[npc] = d end end
function FM.Title(d) return L[d.title] .. (d.part and " - " .. L[d.part] or "") end
-- how many Reals a boss gives; 0 = nobody has seen one yet
function FM.Gives(d, npc)
  local seen = type(Q.db.reals) == "table" and Q.db.reals[npc]
  -- (never less than the lists say: a loot line can miss some)
  if type(seen) == "number" and seen > 0 then return max(seen, d.many and d.many[npc] or 1) end
  if d.unsure and d.unsure[npc] then return 0 end
  return d.many and d.many[npc] or 1
end
function FM.BossName(npc)
  local n = D.db.npc[npc]
  return n and D:Name("c" .. npc) or (npc == 1853 and "Darkmaster Gandling") or ("NPC " .. npc)
end

-- a battleground in the game's language
local BG_AREA = { ["Alterac Valley"] = 2597, ["Warsong Gulch"] = 3277, ["Arathi Basin"] = 3358 }
function FM.BGName(name) return BG_AREA[name] and Q.GearGuide.AreaName(BG_AREA[name]) or name end
-- ------------------------------------------------------------------ today: what you've killed, until the daily reset
local function now() return (GetServerTime and GetServerTime()) or (time and time()) or 0 end
function FM.ResetIn()
  local f = C_DateAndTime and C_DateAndTime.GetSecondsUntilDailyReset
  local ok, s = pcall(f or function() return nil end)
  if ok and not Q.Secret(s) and type(s) == "number" and s > 0 then return s end
  local f2 = GetQuestResetTime
  ok, s = pcall(f2 or function() return nil end)
  if ok and not Q.Secret(s) and type(s) == "number" and s > 0 then return s end
  return 86400 - now() % 86400, true               -- (a guess: asked again until the game knows)
end
-- { reset = when it starts over, done = { [npc] = true } } of this character
function FM.Today()
  local r = Q.char.reals
  if type(r) ~= "table" or type(r.done) ~= "table" or type(r.reset) ~= "number" or now() >= r.reset then
    local s, guess = FM.ResetIn()
    r = { reset = now() + s, done = {}, guess = guess }
    Q.char.reals = r
  elseif r.guess then
    local s, guess = FM.ResetIn()
    if not guess then r.reset, r.guess = now() + s, nil end
  end
  return r
end
function FM.Left(d)
  local done, left, all = FM.Today().done, 0, 0
  for _, npc in ipairs(d.bosses) do
    local n = FM.Gives(d, npc)
    all = all + n
    if not done[npc] then left = left + n end
  end
  return left, all
end
function FM.LeftToday()
  local left, all = 0, 0
  for _, d in ipairs(FM.DUNGEONS) do local a, b = FM.Left(d); left, all = left + a, all + b end
  return left, all
end
local function changed()
  FM.Refresh()
  if FM.On() then P:Replan(0.5) end
end
function FM.SetDone(npc, v)
  FM.Today().done[npc] = v and true or nil
  changed()
end
-- your Reals: an item in your bags or a currency, whichever the game keeps them as
local curID
function FM.Have()
  local n = 0
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  local ok, c = pcall(f or function() return 0 end, FM.REAL, true)
  if ok and not Q.Secret(c) then n = tonumber(c) or 0 end
  if n > 0 then return n end
  local C = C_CurrencyInfo
  if not C then return n end
  if curID and C.GetCurrencyInfo then
    local ok2, i = pcall(C.GetCurrencyInfo, curID)
    if ok2 and type(i) == "table" and not Q.Secret(i.quantity) then return tonumber(i.quantity) or 0 end
  end
  local want = Q.GetItemInfo(FM.REAL) or "Tarnished Undermine Real"
  if C.GetCurrencyListSize and C.GetCurrencyListInfo then
    local ok2, size = pcall(C.GetCurrencyListSize)
    for i = 1, ok2 and not Q.Secret(size) and tonumber(size) or 0 do
      local ok3, e = pcall(C.GetCurrencyListInfo, i)
      if ok3 and type(e) == "table" and not Q.Secret(e.name) and (e.name == want or e.name == "Tarnished Undermine Real") then
        curID = e.currencyID or curID
        return not Q.Secret(e.quantity) and tonumber(e.quantity) or 0
      end
    end
  end
  return n
end
-- not all of what it costs is in your bags
function FM.Banked(cost)
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  local ok, c = pcall(f or function() end, FM.REAL)
  local ok2, all = pcall(f or function() end, FM.REAL, true)
  return ok and ok2 and not Q.Secret(c) and not Q.Secret(all) and (tonumber(all) or 0) >= cost and (tonumber(c) or 0) < cost
end
-- days it takes with every boss every day: 0 = you can buy it now, 1 = today
function FM.Days(need)
  if need <= 0 then return 0 end
  local left, all = FM.LeftToday()
  if need <= left then return 1 end
  if all <= 0 then return nil end
  return 1 + ceil((need - left) / all)
end
function FM.DaysText(need)
  local n = FM.Days(need)
  if n == 0 then return L["you have enough"] end
  if n == 1 then return L["possible today, with every boss that's left"] end
  return n and L("about %d days with every boss, every day", n) or ""
end

-- a boss died (Runs.lua sees it): ticked off; a Real looted right after says how many that boss gives
local last
Q:On("QC_BOSS_DIED", function(name, npc, how)
  if how == "corpse" then return end               -- (dead already when you came: maybe not your kill, maybe yesterday's)
  npc = ALIAS[npc] or npc
  if not (npc and bossOf[npc]) then
    if type(name) ~= "string" or Q.Secret(name) then return end
    if not next(byName) then
      for id in pairs(bossOf) do
        byName[FM.BossName(id):lower()] = id
        local e = D:EName("c" .. id)
        if e then byName[e:lower()] = id end
      end
      for from, to in pairs(ALIAS) do
        byName[FM.BossName(from):lower()] = to
        local e = D:EName("c" .. from)
        if e then byName[e:lower()] = to end
      end
    end
    npc = byName[name:lower()]
  end
  if not npc then return end
  last = { npc = npc, t = GetTime and GetTime() or 0 }
  if not FM.Today().done[npc] then FM.SetDone(npc, true) end
end)
Q:On("CHAT_MSG_LOOT", function(text)
  if Q.Secret(text) or type(text) ~= "string" or not text:find("item:" .. FM.REAL, 1, true) then return end
  local who, link, n = nil, nil, nil
  if Q.Runs and Q.Runs.ParseLoot then who, link, n = Q.Runs.ParseLoot(text) end
  local me = Q.UnitName and Q.UnitName("player") or "you"
  if link and who == me and last and (GetTime and GetTime() or 0) - last.t < 60 then
    Q.db.reals = type(Q.db.reals) == "table" and Q.db.reals or {}
    Q.db.reals[last.npc] = min(5, tonumber(n) or 1)
    last = nil
  end
  Q.After(0.5, changed)
end)

-- ------------------------------------------------------------------ reputation
FM.NEED = { [3] = 0, [4] = 3000, [5] = 9000, [6] = 21000, [7] = 42000 }     -- from Neutral, in all (4 Friendly ... 7 Exalted)
-- battleground quartermasters: what their gear needs (not in the game's item data)
local REP = {}
local function rep(h, a, stand, from, to) for id = from, to do REP[id] = { H = h, A = a, stand = stand } end end
rep(729, 730, 5, 19083, 19098); rep(729, 730, 6, 19099, 19104)
rep(729, 730, 7, 19308, 19312); rep(729, 730, 7, 19315, 19315); rep(729, 730, 7, 19321, 19321); rep(729, 730, 7, 19323, 19325); rep(729, 730, 7, 21563, 21563)
rep(889, 890, 5, 19510, 19541); rep(889, 890, 6, 19542, 19573); rep(889, 890, 7, 19578, 19578); rep(889, 890, 7, 19580, 19584)
rep(889, 890, 7, 19587, 19587); rep(889, 890, 7, 19589, 19590); rep(889, 890, 7, 19595, 19597); rep(889, 890, 7, 22651, 22651)
rep(889, 890, 7, 22673, 22676); rep(889, 890, 7, 22740, 22741); rep(889, 890, 7, 22747, 22753)
-- (the level 18 pieces ask for what the same piece asks for at 28 to 58; the runes: Friendly)
for _, id in ipairs({ 20426, 20427, 20428, 20429, 20431, 20439, 20442, 20444 }) do rep(889, 890, 5, id, id) end
for _, id in ipairs({ 20425, 20430, 20434, 20437, 20438, 20440, 20441, 20443 }) do rep(889, 890, 6, id, id) end
rep(889, 890, 4, 21565, 21568)
local BG = {
  [729] = { map = "Alterac Valley", word = "Alterac", ways = { "Towers, graveyards and mines your team takes, the captain and the general", "Marks of Honor handed in at the battlemasters' quests: 100 to 150 each time" } },
  [889] = { map = "Warsong Gulch", word = "Warsong", ways = { "35 for every flag your team captures", "Marks of Honor handed in: 50 to 100 each time" } },
  [510] = { map = "Arathi Basin", word = "Arathi", ways = { "Resources your team collects, whoever wins", "Marks of Honor handed in: 50 to 100 each time" } },
}
BG[2799] = { map = "Darkspear Islands", word = "Darkspear Islands", ways = { "Every match, more for a win", "Marks of Honor handed in: 50 to 100 each time" } }
BG[730], BG[890], BG[509], BG[2798] = BG[729], BG[889], BG[510], BG[2799]
FM.BG = BG
function FM.IsBG(id) return REP[id] end                 -- (one of the battlegrounds' list: the same id for both sides there)
-- the standing an item asks for: faction, standing (4 Friendly ... 7 Exalted)
local repItem
function FM.RepOf(id)
  local r = D:Item(id)
  if r and (r[13] or 0) > 0 and (r[14] or 0) >= 4 then return r[13], r[14] end
  if REP[id] then return REP[id][side()], REP[id].stand end
  local gi = Q.GearGuide and Q.GearGuide.Item(id)
  for _, s in ipairs(gi and gi.src or {}) do if s[1] == "r" and s[2] and (s[3] or 0) >= 4 then return s[2], min(7, s[3] - 1 >= 4 and s[3] - 1 or 4) end end
  if not repItem then
    repItem = {}
    for f, t in pairs(D.db.repitem or {}) do for st, l in pairs(t) do for _, i in ipairs(l) do repItem[i] = { f, st } end end end
  end
  if repItem[id] and repItem[id][2] >= 4 then return repItem[id][1], repItem[id][2] end
end
-- where you stand: standing (0 Hated ... 7 Exalted), points from Neutral 0; nil while the game doesn't know the faction yet
function FM.Standing(fac)
  local f = C_Reputation and C_Reputation.GetFactionDataByID
  if f then
    local ok, d = pcall(f, fac)
    if ok and type(d) == "table" and not Q.Secret(d.reaction) and not Q.Secret(d.currentStanding) and type(d.reaction) == "number" then
      return d.reaction - 1, tonumber(d.currentStanding) or 0
    end
  elseif GetFactionInfoByID then
    local ok, _, _, reaction, _, _, value = pcall(GetFactionInfoByID, fac)
    if ok and not Q.Secret(reaction) and type(reaction) == "number" then return reaction - 1, tonumber(value) or 0 end
  end
end
function FM.FacName(fac)
  if C_Reputation and C_Reputation.GetFactionDataByID then
    local ok, d = pcall(C_Reputation.GetFactionDataByID, fac)
    if ok and type(d) == "table" and type(d.name) == "string" and not Q.Secret(d.name) then return d.name end
  end
  local n = D.db.rfac and D.db.rfac[fac]
  return type(n) == "string" and n or L["a reputation"]
end
-- points still missing for a standing
function FM.ToGo(fac, stand)
  local _, v = FM.Standing(fac)
  return max(0, (FM.NEED[stand] or 0) - (v or 0)), v or 0
end
-- "Frostwolf Clan: Exalted (18,500 to go)"
function FM.Num(n)
  local s = tostring(floor(n + 0.5))
  while true do local a, k = s:gsub("^(%-?%d+)(%d%d%d)", "%1,%2"); s = a; if k == 0 then return s end end
end
function FM.RepText(id)
  local fac, stand = FM.RepOf(id)
  if not fac then return nil end
  local go = FM.ToGo(fac, stand)
  return FM.FacName(fac) .. ": " .. L[Q.Gear.STANDING[stand] or "Friendly"] .. " (" .. (go > 0 and L("%s to go", FM.Num(go)) or L["you have it"]) .. ")"
end
-- which quests and mobs give a reputation: { quests = { id ... }, mobs = { id ... } }, looked through once
local index, indexOf
local function givers(fac)
  if not index or indexOf ~= D.db then
    index, indexOf = {}, D.db
    local function add(f, k, id)
      local e = index[f]
      if not e then e = { quests = {}, mobs = {} }; index[f] = e end
      e[k][#e[k] + 1] = id
    end
    for q, t in pairs(D.db.qrep or {}) do for f, n in pairs(t) do if type(f) == "number" and type(n) == "number" and n > 0 then add(f, "quests", q) end end end
    for npc, l in pairs(D.db.krep or {}) do for _, e in ipairs(l) do if (e[2] or 0) > 0 then add(e[1], "mobs", npc) end end end
  end
  return index[fac] or { quests = {}, mobs = {} }
end
-- can the route start on a quest, or on one it waits for: in your log, or to be had now from somebody with a known spot. ok = what
-- was looked at already
local function giverSpot(info)
  -- (an item starts it: in your bags, or to be had outside of a dungeon or raid)
  if info.startItem then
    if Q.GearGuide.Have(info.startItem) then return true end
    for _, e in ipairs(D:ItemSources(info.startItem, 8)) do
      for _, p in ipairs(D:Points(e.key)) do if not p.dungeon and (p.i == 0 or p.i == 1) then return true end end
    end
  end
  for _, k in ipairs(info.givers or {}) do if #D:Points(k) > 0 then return true end end
  return false
end
local function doable(id, ok, depth)
  if ok[id] ~= nil then return ok[id] end
  ok[id] = false
  local QS = Q.Quests
  local info = QS:Info(id)
  if QS.log[id] then ok[id] = true; return true end
  if not info or depth > 40 then return false end
  if QS:Available(id) then ok[id] = giverSpot(info); return ok[id] end
  if (info.min or 1) > (Q.player.level or 60) or QS.RepBlock(id, info.givers) then return false end
  local x = info.x
  for _, pre in ipairs(x[4] or {}) do
    pre = math.abs(pre)
    if not QS.done[pre] and not doable(pre, ok, depth + 1) then return false end
    if not QS.done[pre] then ok[id] = true end
  end
  if x[3] then
    local any = false
    for _, pre in ipairs(x[3]) do
      pre = math.abs(pre)
      if QS.done[pre] then any = nil; break end
      if doable(pre, ok, depth + 1) then any = true end
    end
    if any == false then ok[id] = false else ok[id] = ok[id] or any == true end
  end
  return ok[id]
end
-- a hand-in that wants more standing than you have (QS.RepBlock only knows quests the route may take)
local function repShut(x, fac)
  local need = x[19]
  if type(need) == "table" and need[1] then
    local _, v = FM.Standing(need[1])
    if (v or 0) < (need[2] or 0) then return true end
  end
  return (FM.Standing(fac) or 3) < 3          -- (unfriendly: they don't talk to you)
end
-- where a reputation comes from: quests you can do once (now; `later` = how many more when you're higher, from level laterMin;
-- `shut` = how many wait for something else: a higher standing, a giver nobody has found),
-- mobs, a battleground, things handed in again and again
function FM.Sources(fac)
  local out = { quests = {}, mobs = {}, again = {}, bg = BG[fac], points = 0, later = 0, shut = 0 }
  local ok = {}
  local QS = Q.Quests
  local st = FM.Standing(fac) or 3
  local lv = Q.player.level or 60
  local from = givers(fac)
  for _, q in ipairs(from.quests) do
    local n = D.db.qrep[q][fac]
    if not QS.done[q] then
      local x = D:QuestExtra(q)
      if not x or QS.RaceOK(x[1] or 0, Q.player.race, Q.player.faction) then
        local info = QS:Info(q)
        if info and not info.repeatable and (info.min or 1) > lv and not QS.log[q] then
          out.later = out.later + 1
          out.laterMin = min(out.laterMin or 99, info.min)
        elseif info and not info.repeatable and not doable(q, ok, 0) then out.shut = out.shut + 1
        elseif info and not info.repeatable then
          out.quests[#out.quests + 1] = { q, n }
          out.points = out.points + n
        elseif n >= 10 and D.db.quest[q] and (tonumber(D.db.quest[q][3]) or 1) <= lv and x and ((tonumber(x[13]) or 0) % 2 == 1 or QS.RepTurnIn(q, x))
          -- (your class, your trade, enough standing, somebody to give it to)
          and not QS.OfRaid(x[11]) and Q.HasBit(x[2], Q.player.classID) and (not x[14] or QS.HasSkill(x[14])) and not repShut(x, fac) and giverSpot({ givers = D:Givers(q) or {}, startItem = D.startItem[q] }) then out.again[#out.again + 1] = { q, n } end
      end
    end
  end
  for _, npc in ipairs(from.mobs) do
    local rec = D.db.npc[npc]
    for _, e in ipairs(D.db.krep[npc]) do
      -- (up to the standing the kills count to; no elites or bosses - a loop alone)
      if e[1] == fac and (e[2] or 0) > 0 and (e[3] or 7) > st and rec and (rec[5] or 0) == 0 and (rec[4] or 0) <= (Q.player.level or 60) + 2 then
        local pts = D:Points("c" .. npc)
        if #pts > 0 and not pts[1].dungeon and pts[1].i ~= nil and (pts[1].i == 0 or pts[1].i == 1) then
          out.mobs[#out.mobs + 1] = { npc, e[2], #pts, pts, e[3] or 7 }
        end
      end
    end
  end
  table.sort(out.quests, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
  table.sort(out.again, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
  table.sort(out.mobs, function(a, b) local x, y = a[2] * min(a[3], 40), b[2] * min(b[3], 40); if x ~= y then return x > y end return a[1] < b[1] end)
  return out
end
-- the reputations its mobs cost you, by name (the first few places it would lead you to)
function FM.Lowers(fac, src)
  local seen, out = {}, {}
  for i = 1, min(8, #src.mobs) do
    for _, e in ipairs(D.db.krep[src.mobs[i][1]] or {}) do
      if e[1] ~= fac and (e[2] or 0) < 0 and not seen[e[1]] and FM.Yours(e[1]) then seen[e[1]] = true; out[#out + 1] = FM.FacName(e[1]) end
    end
  end
  table.sort(out)
  return out
end
-- every reputation there is for you: { { fac, group = 1 cities / 2 battlegrounds / 3 goblin towns / 4 the rest } ... }, by group and name
-- (not a reputation: trade specialisations, headings, leftovers and test entries of the game's list)
local NOT = {}
for _, f in ipairs({ 46, 67, 70, 83, 86, 169, 289, 469, 549, 550, 551, 569, 570, 571, 574, 629, 709, 789, 891, 892, 2719, 2800, 2801, 2802, 2807 }) do NOT[f] = true end
local ONLY = { [729] = "H", [889] = "H", [510] = "H", [2798] = "H", [730] = "A", [890] = "A", [509] = "A", [2799] = "A" }
FM.GROUPS = { "Cities", "Battlegrounds", "Goblin towns", "Other reputations" }
-- could you have it: your side's (or everybody's)
function FM.Yours(fac)
  if NOT[fac] then return false end
  local s = ONLY[fac]
  if not s then
    local i = D.db.rfaci and D.db.rfaci[fac]
    s = i and (i[1] == "a" and "A" or i[1] == "h" and "H") or nil
  end
  return s == nil or s == side()
end
function FM.All()
  local out = {}
  for fac in pairs(D.db.rfac or {}) do
    if type(fac) == "number" and FM.Yours(fac) then
      local from, ok = givers(fac), BG[fac] ~= nil
      if not ok and #from.mobs > 0 then ok = true end
      for _, q in ipairs(ok and {} or from.quests) do
        local x = D:QuestExtra(q)
        if not x or Q.Quests.RaceOK(x[1] or 0, Q.player.race, Q.player.faction) then ok = true; break end
      end
      if not ok then local s, v = FM.Standing(fac); ok = s ~= nil and v ~= 0 end
      if ok then
        local p = D.db.rfaci and D.db.rfaci[fac] and D.db.rfaci[fac][2]
        out[#out + 1] = { fac = fac, name = FM.FacName(fac), group = BG[fac] and 2 or (p == 67 or p == 469) and 1 or p == 169 and 3 or 4 }
      end
    end
  end
  table.sort(out, function(a, b) if a.group ~= b.group then return a.group < b.group end if a.name ~= b.name then return a.name < b.name end return a.fac < b.fac end)
  return out
end
-- what it sells: { [standing] = { item ... } }, best first
local goods = {}
function FM.Rewards(fac)
  if goods[fac] and goods.of == D.db then return goods[fac] end
  if goods.of ~= D.db then goods = { of = D.db } end
  local out, seen = {}, {}
  local function add(st, id) if st >= 3 and st <= 7 and not seen[id] and D:Item(id) then seen[id] = true; out[st] = out[st] or {}; table.insert(out[st], id) end end
  for st, l in pairs(D.db.repitem and D.db.repitem[fac] or {}) do for _, id in ipairs(l) do add(st, id) end end
  for id, r in pairs(REP) do if r.H == fac or r.A == fac then add(r.stand, id) end end
  for _, l in pairs(out) do table.sort(l, function(a, b) local x, y = D:Item(a)[2] or 0, D:Item(b)[2] or 0; if x ~= y then return x > y end return a < b end) end
  goods[fac] = out
  return out
end
-- its nearest quartermaster with a spot in the world, or nil
function FM.Quarter(fac)
  local r = D.db.repnpc and D.db.repnpc[fac]
  local all, keys = {}, {}
  for _, npc in ipairs(r and r.q or {}) do
    local spots = {}
    local s = D.db.nfac and D.db.nfac[npc]
    if s == nil or s == "AH" or s == side() then for _, q in ipairs(D:Points("c" .. npc)) do if q.i == 0 or q.i == 1 then spots[#spots + 1] = q end end end
    if #spots > 0 then all["c" .. npc] = { npc, spots }; keys[#keys + 1] = "c" .. npc end
  end
  if #keys == 0 then return nil end
  local _, k = P.NearestOf(keys, P.Outside)
  local e = all[k or keys[1]]
  return e[1], e[2]
end
-- can you join a battleground yet? (as the game says; nil = it doesn't say)
local BGID = { ["Alterac Valley"] = 1, ["Warsong Gulch"] = 2, ["Arathi Basin"] = 3 }
function FM.BGOpen(map)
  for i = 1, GetNumBattlegroundTypes and tonumber(GetNumBattlegroundTypes()) or 0 do
    -- (by its number: the name is in the client's language)
    local ok, name, can, _, _, id = pcall(GetBattlegroundInfo, i)
    if ok and not Q.Secret(name) and not Q.Secret(can) and not Q.Secret(id) and (name == map or id ~= nil and id == BGID[map]) and can == false then return false end
  end
end
-- the way a faction is farmed when you don't say: its battleground, else the quests that are left, else its mobs
function FM.BestWay(fac, src)
  src = src or FM.Sources(fac)
  local shut = src.bg and FM.BGOpen(src.bg.map) == false
  if src.bg and not shut then return "bg" end
  if #src.quests > 0 then return "quests" end
  if #src.mobs > 0 then return "mobs" end
  if #src.again > 0 then return "again" end
  if src.later > 0 then return "quests" end
  if shut then return "bg" end
end

-- ------------------------------------------------------------------ the mode
-- the farm that leads the route now; nil while another mode, a focus or a pause goes first
function FM.On()
  local c = Q.char
  local f = c and c.farm
  if type(f) ~= "table" or c.dmode or c.emode or c.xmode or c.gmode or c.focus or P.Paused() or P.Syncing() then return nil end
  return f
end
local function start(f)
  if P.Syncing() then Q:Print(L["You follow your party leader's route - stop following first (/qc sync)."]); return false end
  local c = Q.char
  local dm = c.dmode
  if c.gmode and Q.Grind then Q.Grind.Stop() end
  c.emode, c.xmode, c.focus, c.paused = nil, nil, nil, nil
  c.farm = f
  for k in pairs(P.later) do if type(k) == "string" and k:find("^taskfarm:") then P.later[k] = nil end end
  for k in pairs(c.noTask or {}) do if type(k) == "string" and k:find("^farm:") then c.noTask[k] = nil end end
  if dm then P:DungeonMode(nil) end
  wipe(P.prefer)
  Q.Arrow.PickedMode()
  P:ModeChanged()
  if Q.Guide then Q.Guide:Refresh() end
  FM.Refresh()
  return true
end
function FM.Stop()
  if not Q.char.farm then return end
  Q.char.farm = nil
  if Q.Arrow then Q.Arrow.Pressed(true) end       -- (back to the menu, not to the route: nothing leads)
  P:ModeChanged()
  if Q.Guide then Q.Guide:Refresh() end
  FM.Refresh()
end
-- farm the Reals for an item (nil: just the Reals)
function FM.Reals(item)
  if not start({ kind = "reals", item = item }) then return end
  local cost = item and FM.COST[item]
  if cost then Q:Print(L("%s costs %d Reals: you have %d - %s.", Q.GearGuide.Name(item), cost, FM.Have(), FM.DaysText(cost - FM.Have()))) end
end
function FM.Rep(fac, stand, item, way)
  way = way or FM.BestWay(fac)
  if not way then
    Q:Print(FM.Sources(fac).shut > 0 and L("%s: nothing you can do for it now - its other quests need something first.", FM.FacName(fac)) or L("%s: Questicus doesn't know where that reputation comes from yet.", FM.FacName(fac)))
    return
  end
  if not start({ kind = "rep", fac = fac, stand = stand or 7, item = item, way = way }) then return end
  Q:Print(L("Farming reputation: %s to %s, %s to go.", FM.FacName(fac), L[Q.Gear.STANDING[stand or 7]], FM.Num(FM.ToGo(fac, stand or 7))))
end
-- the standing is reached (and the game knows the faction)
local function reached(f) return FM.ToGo(f.fac, f.stand) <= 0 and select(2, FM.Standing(f.fac)) ~= nil end
-- the quests of a reputation farm (FM.set, read by the planner: the route does only these). None left: the next best way
local function questSet(f)
  local set = {}
  f.wait = nil
  -- (noq: the route found no way to any of them - until something about your quests changes)
  for _, e in ipairs(f.noq and {} or FM.Sources(f.fac).quests) do
    for id in pairs((Q.Quests.log[e[1]] and { [e[1]] = true }) or P.NeedChain(e[1]) or {}) do set[id] = true end
  end
  if next(set) then return set end
  -- (all done: the next best way)
  local src = FM.Sources(f.fac)
  if f.noq then src.shut = src.shut + #src.quests; src.quests = {} end
  f.way = FM.BestWay(f.fac, src)
  -- (quests were what you picked: back to them once your log is another one)
  if f.noq and f.way and f.way ~= "quests" then f.back = Q.Quests.logCount or 0 end
  if f.way == "quests" then f.wait = src.laterMin; return nil end                          -- (more of them when you're higher)
  if not f.way then
    Q:Print(src.shut > 0 and L("%s: nothing you can do for it now - its other quests need something first.", FM.FacName(f.fac)) or L("%s: every quest Questicus knows for it is done.", FM.FacName(f.fac)))
    Q.char.farm = nil
  end
  return nil
end
-- a quest farm whose quests the planner can't lead to (an escort only a group can do, a boat you can't take ...): the next way
Q:On("QC_PLAN_UPDATED", function()
  local f = FM.On()
  if not (f and f.kind == "rep" and f.way == "quests" and FM.set) then return end
  for _, s in ipairs(P.steps or {}) do for _, id in ipairs(s.quests or {}) do if FM.set[id] then return end end end
  if not D:PlayerPos() then return end
  f.noq = true
  P:Replan(0.2)
end)
local function again(level)
  local f = Q.char and Q.char.farm
  if type(f) ~= "table" then return end
  if f.back and not level and f.back == (Q.Quests.logCount or 0) then return end
  f.noq = nil
  if f.back then f.way, f.back = "quests", nil end
end
Q:On("QC_QUESTS_CHANGED", function() again() end)
Q:On("PLAYER_LEVEL_UP", function() again(true) end)
local function nearest(points)
  local p, t = P.NearestPoint(points)
  return p, t and t * 7
end
local function step(key, text, short, point, lines, tex)
  local task = { key = "farm:" .. key, farm = true, tex = tex, text = text, short = short, lines = lines, why = {} }
  return { type = "task", task = task, key = "task:" .. task.key, quests = {}, titles = {}, why = task.why, point = point, unknown = nil }
end
local CHECK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t "
local OPEN = "|TInterface\\RaidFrame\\ReadyCheck-NotReady:12|t "
function FM.BossLines(d)
  local done, out = FM.Today().done, {}
  for _, npc in ipairs(d.bosses) do
    local n = FM.Gives(d, npc)
    out[#out + 1] = "  " .. (done[npc] and CHECK or OPEN) .. Q.Color(done[npc] and T.HEX.dim or T.HEX.white, FM.BossName(npc))
      .. (n > 1 and Q.Color(T.HEX.gold, " x" .. n) or n == 0 and Q.Color(T.HEX.dim, " ?") or "")
  end
  return out
end
-- the dungeon you're in now, if it's one of these (its wings: every part of it)
local function inside()
  local e = Q.Bosses and GetInstanceInfo and select(2, GetInstanceInfo()) == "party" and Q.Bosses:Current()
  return e and e.area
end
local function clock(sec) return sec >= 3600 and L("%dh %dm", floor(sec / 3600), floor(sec % 3600 / 60)) or L("%d min", max(1, floor(sec / 60))) end
FM.Clock = clock
-- the route of a farm: steps as tasks (Planner's Build); nil = no farm, or its quests are the route
local function route()
  local f = FM.On()
  FM.set = nil
  if not f then return nil end
  if f.kind == "rep" and f.way == "quests" and not reached(f) then
    FM.set = questSet(f)
    if FM.set then return nil end                  -- (the planner routes these quests)
    if f.wait and FM.On() then
      return { step("later", L("%s: its next quests start at level %d.", FM.FacName(f.fac), f.wait), FM.FacName(f.fac), nil,
        { "  " .. L["Level up first - Stop brings your normal route back."] }, "Interface\\Icons\\INV_Misc_PocketWatch_01") }
    end
    if not FM.On() then P:Replan(0.2); return nil end
  end
  local steps = {}
  if f.kind == "reals" then
    local cost = f.item and FM.COST[f.item]
    if cost and FM.Have() >= cost then
      local p = nearest(D:Points("c" .. FM.TRADER))
      steps[1] = step("buy", L("Buy %s from %s", Q.Color("a335ee", Q.GearGuide.Name(f.item)), D:Name("c" .. FM.TRADER)), L("Buy %s", Q.GearGuide.Name(f.item)), p,
        { "  " .. L("You have the %d Reals it costs.", cost), FM.Banked(cost) and "  " .. L["Some are in your bank: take them along."] or nil }, "Interface\\Icons\\INV_Misc_Coin_02")
      return steps
    end
    local here, list = inside(), {}
    for i, d in ipairs(FM.DUNGEONS) do
      local left, all = FM.Left(d)
      if left > 0 then                             -- (those you took off the route: FM.Steps)
        local p, dist = nearest(D:Entrance(d.area))
        local me = P.From()
        list[#list + 1] = { d = d, left = left, all = all, p = p, i = i, here = here == d.area, far = not (p and me and me.i == p.i), way = dist }
      end
    end
    -- (the dungeon you're in, then the ones on your continent, most Reals first)
    table.sort(list, function(a, b)
      if a.here ~= b.here then return a.here end
      if a.far ~= b.far then return b.far end
      if a.left ~= b.left then return a.left > b.left end
      return a.i < b.i
    end)
    for _, e in ipairs(list) do
      steps[#steps + 1] = step(e.d.key, Q.Color("c08cff", FM.Title(e.d)) .. "  " .. L("%d Reals left today", e.left), FM.Title(e.d), e.p, FM.BossLines(e.d), Q.MEDIA .. "i_portal")
    end
    if #steps == 0 then
      local at = FM.Today().reset
      if FM.waitFor ~= at then                       -- (one timer a day, not one a build)
        FM.waitFor = at
        Q.After(max(2, at - now() + 2), function() FM.waitFor = nil; if FM.On() then changed() end end)
      end
      steps[1] = step("wait", L("Every boss is done for today. They're back in %s.", clock(max(60, FM.Today().reset - now()))), L["Reals: done for today"], nil, nil, "Interface\\Icons\\INV_Misc_PocketWatch_01")
    end
    return steps
  end
  -- reputation
  local go, v = FM.ToGo(f.fac, f.stand)
  if reached(f) then
    local p
    if f.item then
      local spots = {}
      for _, npc in ipairs(D:Sellers(f.item)) do
        local s = D.db.nfac and D.db.nfac[npc]
        if s == nil or s == "AH" or s == side() then for _, q in ipairs(D:Points("c" .. npc)) do if q.i == 0 or q.i == 1 then spots[#spots + 1] = q end end end
      end
      p = nearest(spots)
    end
    local text = f.item and L("Buy %s", Q.Color("a335ee", Q.GearGuide.Name(f.item))) or L("You reached %s with %s.", L[Q.Gear.STANDING[f.stand]], FM.FacName(f.fac))
    steps[1] = step("repdone", text, text, p, { "  " .. L("You reached %s with %s.", L[Q.Gear.STANDING[f.stand]], FM.FacName(f.fac)) }, "Interface\\Icons\\INV_Misc_Coin_02")
    return steps
  end
  local src = FM.Sources(f.fac)
  -- (its mobs count only up to a standing, a hand-in can be used up: on with the next best way)
  if (f.way == "mobs" and #src.mobs == 0) or (f.way == "again" and #src.again == 0) then
    if f.noq then src.quests = {} end
    local w = FM.BestWay(f.fac, src)
    if w and w ~= f.way then f.way = w; return route() end
  end
  if f.way == "bg" and src.bg then
    local spots = {}
    for id, n in pairs(D.db.npc) do
      if n[2] and n[2]:find("Battlemaster", 1, true) and n[2]:find(src.bg.word, 1, true) then
        local s = D.db.nfac and D.db.nfac[id]
        if s == nil or s == "AH" or s == side() then for _, q in ipairs(D:Points("c" .. id)) do if q.i == 0 or q.i == 1 then spots[#spots + 1] = q end end end
      end
    end
    local lines = {}
    for i, w in ipairs(src.bg.ways) do lines[i] = "  - " .. L[w] end
    steps[1] = step("bg", L("Play %s", Q.Color(T.HEX.gold, FM.BGName(src.bg.map))) .. "  " .. L["- join at a battlemaster or from your own PvP window"], L("Play %s", FM.BGName(src.bg.map)), nearest(spots), lines, "Interface\\Icons\\INV_BannerPVP_0" .. (side() == "H" and 1 or 2))
  elseif f.way == "mobs" then
    for i = 1, min(8, #src.mobs) do
      local m = src.mobs[i]
      local p = nearest(m[4])
      local cap = min(FM.NEED[m[5]] or 42000, FM.NEED[f.stand])
      local lines = { "  " .. L("+%d for each - about %s kills for the rest", m[2], FM.Num(ceil(max(0, min(go, cap - v)) / m[2]))) }
      if m[5] < f.stand then lines[2] = "  " .. L("Counts until you are %s", L[Q.Gear.STANDING[m[5]] or "Exalted"]) end
      steps[#steps + 1] = step("mob" .. m[1], L("Kill %s", Q.Color(T.HEX.gold, D:Name("c" .. m[1]))), L("Kill %s", D:Name("c" .. m[1])), p, lines, "Interface\\Icons\\INV_Sword_04")
    end
  else
    for i = 1, min(10, #src.again) do
      local q = src.again[i]
      local giver
      for _, g in ipairs(D.db.qg and D.db.qg[q[1]] or {}) do giver = giver or (type(g) == "number" and "c" .. g or type(g) == "string" and g) end
      steps[#steps + 1] = step("again" .. q[1], L("Hand in %s", Q.Color(T.HEX.gold, Q.ProfGuide.QuestName(q[1]))), Q.ProfGuide.QuestName(q[1]), giver and nearest(D:Points(giver)) or nil,
        { "  " .. L("+%d each time - about %d times for the rest", q[2], ceil(go / q[2])) }, "Interface\\Icons\\INV_Misc_Note_01")
    end
  end
  if #steps == 0 then
    steps[1] = step("none", L("%s: Questicus doesn't know where that reputation comes from yet.", FM.FacName(f.fac)), FM.FacName(f.fac), nil, nil, "Interface\\Icons\\INV_Misc_QuestionMark")
  end
  return steps
end
-- "Skip" (P.later) = after the others, "Remove from route" (noTask) = gone, unless nothing is left
local skips = 0
function FM.Skip(key) skips = skips + 1; P.later["task" .. key] = skips end
function FM.Steps()
  local steps = route()
  if not steps then return nil end
  local first, last = {}, {}
  for _, s in ipairs(steps) do
    if not (Q.char.noTask and Q.char.noTask[s.task.key]) then
      local l = P.later["task" .. s.task.key] and last or first
      l[#l + 1] = s
    end
  end
  table.sort(last, function(a, b)
    local x, y = P.later["task" .. a.task.key], P.later["task" .. b.task.key]
    x, y = type(x) == "number" and x or 0, type(y) == "number" and y or 0
    if x ~= y then return x < y end
    return a.task.key < b.task.key
  end)
  for _, s in ipairs(last) do first[#first + 1] = s end
  return #first > 0 and first or steps
end
-- the strip at the top of the guide: icon, name, what's missing, how long, share done; nil = no farm on
function FM.Strip()
  local f = FM.On()
  if not f then return nil end
  local icon = f.item and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(f.item)
  if f.kind == "reals" then
    local cost, have = f.item and FM.COST[f.item], FM.Have()
    if not cost then
      return { icon = "Interface\\Icons\\INV_Misc_Coin_02", name = L["Farming Reals"], sub = L("You have %d. %d left today.", have, (FM.LeftToday())), part = 0, item = FM.REAL }
    end
    return { icon = icon or "Interface\\Icons\\INV_Misc_Coin_02", name = Q.GearGuide.Name(f.item), item = f.item, part = min(1, have / cost),
      sub = L("%d of %d Reals - %d to go, %s", have, cost, max(0, cost - have), FM.DaysText(cost - have)) }
  end
  local go, v = FM.ToGo(f.fac, f.stand)
  return { icon = icon or "Interface\\Icons\\INV_BannerPVP_0" .. (side() == "H" and 1 or 2), name = f.item and Q.GearGuide.Name(f.item) or FM.FacName(f.fac), item = f.item,
    part = f.stand == 3 and (go > 0 and max(0, 1 - go / 6000) or 1) or min(1, max(0, v) / (FM.NEED[f.stand] or 42000)),
    -- (up to Neutral from below: the way still to go)
    sub = f.stand == 3 and FM.FacName(f.fac) .. ", " .. L[Q.Gear.STANDING[3]] .. ": " .. (go > 0 and L("%s to go", FM.Num(go)) or L["you have it"])
      or L("%s: %s of %s for %s", FM.FacName(f.fac), FM.Num(max(0, v)), FM.Num(FM.NEED[f.stand] or 0), L[Q.Gear.STANDING[f.stand]]) .. (go > 0 and "" or " - " .. L["you have it"]) }
end

-- ------------------------------------------------------------------ the window: "Reals" (what to buy, bosses of the day), "Reputation"
local win
local W, H = 480, 580
local page, rows, nRow, y = "reals", {}, 0, 0
FM.fold = {}
local function newRow(i)
  local r = CreateFrame("Button", nil, win.body)
  r.hl = T.Glow(r, 0.06)
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.name = T.Text(r, 12, T.c.text); r.name:SetWordWrap(false)
  r.sub = T.Text(r, 10, T.c.dim); r.sub:SetWordWrap(false)
  r.val = T.Text(r, 11, T.c.gold); r.val:SetJustifyH("RIGHT")
  r.go = T.Button(r, "", 96, 20)
  r.go:SetPoint("RIGHT", -6, 0)
  r:SetScript("OnEnter", function(self)
    if not (self.item or self.tip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if self.item then Q.GearWhy.Quiet(function() GameTooltip:SetHyperlink("item:" .. self.item) end); GameTooltip:AddLine(" ") end
    for _, l in ipairs(self.tip or {}) do GameTooltip:AddLine(l, 0.85, 0.85, 0.85, true) end
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  r:SetScript("OnClick", function(self) if self.fn then self.fn() end end)
  rows[i] = r
  return r
end
local function line(kind, name, sub, val, icon, button, fn)
  nRow = nRow + 1
  local r = rows[nRow] or newRow(nRow)
  r.item, r.tip, r.fn = nil, nil, nil
  r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -y); r:SetPoint("TOPRIGHT", 0, -y)
  r.name:ClearAllPoints(); r.sub:ClearAllPoints(); r.val:ClearAllPoints(); r.icon:ClearAllPoints()
  r.icon:SetShown(icon ~= nil)
  local left = 8
  if icon then
    local sz = kind == "small" and 14 or 26
    T.Pic(r.icon, icon, sz); r.icon:SetSize(sz, sz); r.icon:SetPoint("LEFT", kind == "small" and 24 or 6, 0)
    left = kind == "small" and 44 or 40
  end
  local right = button and -112 or -92
  r.go:SetShown(button ~= nil)
  if button then r.go:SetText(button); r.go:SetScript("OnClick", fn) end
  r.name:SetText(name); r.sub:SetText(sub or ""); r.val:SetText(val or "")
  r.name:SetWordWrap(kind == "text")
  r.val:SetPoint("RIGHT", button and -108 or -8, 0)
  local h
  local c = T.c.text
  if kind == "row" then
    h = 36
    r.name:SetPoint("TOPLEFT", left, -4); r.name:SetPoint("TOPRIGHT", right, -4)
    r.sub:SetPoint("BOTTOMLEFT", left, 5); r.sub:SetPoint("BOTTOMRIGHT", right, 5)
  elseif kind == "small" then
    h = 19
    r.name:SetPoint("LEFT", left, 0); r.name:SetPoint("RIGHT", -60, 0)
  elseif kind == "head" then
    h, c = 26, T.c.gold
    r.name:SetPoint("BOTTOMLEFT", 6, 5); r.name:SetPoint("BOTTOMRIGHT", -80, 5)
  else
    c = T.c.dim
    r.name:SetPoint("TOPLEFT", 8, -3); r.name:SetWidth(W - 40)
    h = max(16, (r.name:GetStringHeight() or 12) + 6)
  end
  r.name:SetTextColor(c[1], c[2], c[3])
  r:EnableMouse(kind ~= "text")
  r:SetHeight(h); r:Show()
  y = y + h
  return r
end
local function iconOf(id) return C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or "Interface\\Icons\\INV_Misc_QuestionMark" end
-- items of your spec's lists (before raids and PvP) that `want` picks: { id, gain, worn }, biggest gain first
local function mine(want)
  local GG, out, seen = Q.GearGuide, {}, {}
  if not Q.Gear.SpecPicked() then return out end
  local role = Q.Gear:Role()
  for _, slot in ipairs({ "head", "neck", "shoulder", "back", "chest", "wrist", "hands", "waist", "legs", "feet", "finger", "trinket", "onehand", "offhand", "twohand", "ranged", "relic" }) do
    for _, pg in ipairs({ "pre", "pvp" }) do
      for _, e in ipairs(GG.List(role, slot, pg)) do
        if not seen[e[1]] and want(e[1]) then
          seen[e[1]] = true
          local g = GG.Gain(e[1])
          out[#out + 1] = { id = e[1], gain = type(g) == "number" and g or 0, worn = g == "worn" }
        end
      end
    end
  end
  table.sort(out, function(a, b) if a.gain ~= b.gain then return a.gain > b.gain end return a.id < b.id end)
  return out
end
FM.Mine = mine
local function value(e) return e.worn and Q.Color(T.HEX.good, L["you wear it"]) or e.gain > 0 and ("|cff7fdc5a%s|r"):format(Q.Gear.Num(e.gain, true)) or "" end
local function buildReals()
  local have = FM.Have()
  local left, all = FM.LeftToday()
  local f = Q.char.farm
  line("text", L("You have %d Reals. %d left today from every boss, %d on a full day; the bosses are back in %s.", have, left, all, clock(max(60, FM.Today().reset - now()))))
  line("head", L["What to buy, for your spec"])
  local list = mine(function(id) return FM.COST[id] ~= nil end)
  if #list == 0 then line("text", Q.Gear.SpecPicked() and L["Nothing for your spec."] or L["Pick your spec in the gear guide first (/qc bis)."]) end
  for _, e in ipairs(list) do
    local on = f and f.kind == "reals" and f.item == e.id
    local r = line("row", Q.Color("a335ee", Q.GearGuide.Name(e.id)), L("%d Reals", FM.COST[e.id]) .. " - " .. (e.worn and L["done"] or FM.DaysText(FM.COST[e.id] - have)), value(e), iconOf(e.id),
      not e.worn and (on and L["Stop"] or L["Farm it"]) or nil, function() if on then FM.Stop() else FM.Reals(e.id) end end)
    r.item = e.id
  end
  local on = f and f.kind == "reals" and not f.item
  line("row", L["Just the Reals"], L["No item in mind yet: every boss that's left today"], "", "Interface\\Icons\\INV_Misc_Coin_02", on and L["Stop"] or L["Farm it"], function() if on then FM.Stop() else FM.Reals() end end)
  line("head", L["Today's bosses"])
  line("text", L["Ticked off when they die. Click one to tick it yourself. ? = nobody has reported a Real from that one yet."])
  local done = FM.Today().done
  for _, d in ipairs(FM.DUNGEONS) do
    local l, a = FM.Left(d)
    local open = FM.fold[d.key]
    local r = line("row", (open and "-  " or "+  ") .. FM.Title(d), l == 0 and a > 0 and L["done for today"] or L("%d of %d Reals left today", l, a), "", l == 0 and a > 0 and "Interface\\RaidFrame\\ReadyCheck-Ready" or Q.MEDIA .. "i_portal", L["Lead me there"], function()
      local p = nearest(D:Entrance(d.area))
      if p then Q.GearGuide.WayTo(p, FM.Title(d)) end
    end)
    r.fn = function() FM.fold[d.key] = not open or nil; FM.Refresh() end
    if open then
      for _, npc in ipairs(d.bosses) do
        local n = FM.Gives(d, npc)
        local b = line("small", FM.BossName(npc), nil, n == 0 and "?" or tostring(n), done[npc] and "Interface\\RaidFrame\\ReadyCheck-Ready" or "Interface\\RaidFrame\\ReadyCheck-NotReady")
        b.fn = function() FM.SetDone(npc, not done[npc]) end
      end
    end
  end
end
-- the reputations with gear for your spec: { fac, items = { { e, stand } }, top = the biggest gain, need = standing }, best first
function FM.RepList()
  local by, order = {}, {}
  for _, e in ipairs(mine(function(id) return FM.RepOf(id) ~= nil end)) do
    local fac, stand = FM.RepOf(e.id)
    if not by[fac] then by[fac] = { fac = fac, items = {}, top = 0, need = 0 }; order[#order + 1] = by[fac] end
    local b = by[fac]
    b.items[#b.items + 1] = { e = e, stand = stand }
    if not e.worn and e.gain > 0 then b.top = max(b.top, e.gain); b.need = max(b.need, stand) end
  end
  if FM.showFac and not by[FM.showFac] then by[FM.showFac] = { fac = FM.showFac, items = {}, top = 1e9, need = 7 }; order[#order + 1] = by[FM.showFac] end
  table.sort(order, function(a, b) if a.top ~= b.top then return a.top > b.top end return a.fac < b.fac end)
  return order
end
local WAY = { bg = "Battleground", quests = "Quests", mobs = "Kill mobs", again = "Hand things in" }
-- how to raise a reputation: { { key, name, sub }, ... }
function FM.Ways(fac, src)
  local out
  src, out = src or FM.Sources(fac), {}
  local function way(key, sub) out[#out + 1] = { key = key, name = WAY[key], sub = sub } end
  if src.bg then way("bg", FM.BGName(src.bg.map) .. ": " .. (FM.BGOpen(src.bg.map) == false and L["you can't join it yet"] or L[src.bg.ways[1]])) end
  if #src.quests > 0 then
    way("quests", L("%d quests left, %s reputation in all", #src.quests, FM.Num(src.points)) .. (src.later > 0 and ", " .. L("%d more from level %d", src.later, src.laterMin) or ""))
  elseif src.later > 0 then way("quests", L("%d more from level %d", src.later, src.laterMin)); out[#out].later = true
  elseif src.shut > 0 then way("quests", L("%d quests need something first, a higher standing for example", src.shut)); out[#out].later = true end
  if #src.mobs > 0 then way("mobs", L("%s: +%d for each", D:Name("c" .. src.mobs[1][1]), src.mobs[1][2])) end
  if #src.again > 0 then way("again", L("%s: +%d each time", Q.ProfGuide.QuestName(src.again[1][1]), src.again[1][2])) end
  return out
end
local function buildRep()
  line("text", L["Pick any reputation and the route raises it. The ones with gear for your spec come first."])
  local asked = FM.showFac
  FM.showFac = nil
  local order = FM.RepList()
  FM.showFac = asked                             -- (the one that's open stays in its place)
  if not Q.Gear.SpecPicked() then line("text", L["Pick your spec in the gear guide first (/qc bis)."]) end
  local f = Q.char.farm
  local seen, n0 = {}, #order
  for _, b in ipairs(order) do seen[b.fac] = true end
  for _, a in ipairs(FM.All()) do if not seen[a.fac] then order[#order + 1] = { fac = a.fac, items = {}, top = 0, need = 7 } end end
  if asked then local there; for _, b in ipairs(order) do if b.fac == asked then there = true end end if not there then order[#order + 1] = { fac = asked, items = {}, top = 0, need = 7 } end end
  for i, b in ipairs(order) do
    if i == n0 + 1 then line("head", L["All reputations"]) end
    local st, v = FM.Standing(b.fac)
    local open = FM.showFac == b.fac
    local r = line("row", (open and "-  " or "+  ") .. FM.FacName(b.fac), L("You: %s (%s) - %d items", L[Q.Gear.STANDING[st or 3]], FM.Num(v or 0), #b.items), "", "Interface\\Icons\\INV_Misc_Ribbon_01")
    r.fn = function() FM.showFac = not open and b.fac or nil; FM.Refresh() end
    if open then
      for _, x in ipairs(b.items) do
        local on = f and f.kind == "rep" and f.item == x.e.id
        local go = FM.ToGo(b.fac, x.stand)
        local i = line("row", Q.GearGuide.Name(x.e.id), L[Q.Gear.STANDING[x.stand]] .. " - " .. (go > 0 and L("%s to go", FM.Num(go)) or L["you have it"]), value(x.e), iconOf(x.e.id),
          not x.e.worn and (on and L["Stop"] or L["Farm rep"]) or nil, function() if on then FM.Stop() else FM.Rep(b.fac, x.stand, x.e.id) end end)
        i.item = x.e.id
      end
      line("head", L["Ways to raise it"])
      local need = b.need >= 4 and b.need or 7
      local ways = FM.Ways(b.fac)
      for _, k in ipairs(ways) do
        local key, sub = k.key, k.sub
        local on = f and f.kind == "rep" and f.fac == b.fac and f.way == key
        line("row", L[WAY[key]], sub, "", key == "bg" and "Interface\\Icons\\INV_BannerPVP_01" or key == "quests" and "Interface\\GossipFrame\\AvailableQuestIcon" or key == "mobs" and "Interface\\Icons\\INV_Sword_04" or "Interface\\Icons\\INV_Misc_Note_01",
          on and L["Stop"] or L["Do this"], function() if on then FM.Stop() else FM.Rep(b.fac, f and f.fac == b.fac and f.stand or need, f and f.fac == b.fac and f.item or nil, key) end end)
      end
      if #ways == 0 then line("text", L["Questicus doesn't know a way yet."]) end
      local low = FM.Lowers(b.fac, FM.Sources(b.fac))
      if #low > 0 then line("text", L("Careful: killing them lowers %s.", table.concat(low, ", "))) end
    end
  end
end
function FM.Refresh()
  if Q.End then Q.End.Forget() end
  if Q.Hub then Q.Hub.Soon() end
  if not (win and win:IsShown()) then return end
  nRow, y = 0, 0
  if page == "reals" then buildReals() else buildRep() end
  for i = nRow + 1, #rows do rows[i]:Hide() end
  win.body:SetHeight(max(1, y))
  for _, b in ipairs(win.tabs) do b.label:SetTextColor(unpack(b.key == page and T.c.gold or T.c.dim)) end
end
function FM.Show(which, fac)
  if which then page = which end
  if fac then FM.showFac = fac end
  if Q.Hub and Q.Hub.Take(page == "rep" and "rep" or "farm", page) then return end
  if not win then
    win = T.Window("QuesticusFarm", W, H, "Farming", nil)
    win.tabs = {}
    for i, t in ipairs({ { "reals", "Reals" }, { "rep", "Reputation" } }) do
      local b = T.Button(win, t[2], 120, 22)
      b.key = t[1]
      b:SetPoint("TOPLEFT", 10 + (i - 1) * 126, -32)
      b:SetScript("OnClick", function() page = t[1]; win.scroll:SetVerticalScroll(0); FM.Refresh() end)
      win.tabs[i] = b
    end
    win.scroll = CreateFrame("ScrollFrame", nil, win)
    win.scroll:SetPoint("TOPLEFT", 8, -60); win.scroll:SetPoint("BOTTOMRIGHT", -8, 10)
    win.body = CreateFrame("Frame", nil, win.scroll)
    win.body:SetSize(W - 16, 1)
    win.scroll:SetScrollChild(win.body)
    T.Scrolls(win.scroll, win.body, 60)
  end
  if Q.Bosses and Q.Bosses.Front then Q.Bosses.Front(win) else win:Show() end
  FM.Refresh()
end
function FM.Toggle(which)
  if Q.Hub and not Q.Hub.Cfg().own then
    page = which or page
    if page == "rep" then Q.Hub.Flip("rep") else Q.Hub.FlipTab("farm", "reals") end
    return
  end
  if win and win:IsShown() and (not which or which == page) then win:Hide() else FM.Show(which) end end
for _, ev in ipairs({ "UPDATE_FACTION", "BAG_UPDATE_DELAYED", "CURRENCY_DISPLAY_UPDATE", "GET_ITEM_INFO_RECEIVED", "PLAYER_EQUIPMENT_CHANGED", "QC_PREFS_CHANGED" }) do
  Q:On(ev, function()
    if win and win:IsShown() then Q.Throttle("farmwin", 1, FM.Refresh) end
    -- (what's missing changed: the strip and the steps too)
    if ev ~= "GET_ITEM_INFO_RECEIVED" and Q.char and Q.char.farm and FM.On() then Q.Throttle("farmroute", 2, function() if FM.On() then P:Replan(0.2); if Q.Guide then Q.Guide:Refresh() end end end) end
  end)
end
Q:Command("reals", "farm Tarnished Undermine Reals: what they buy for your spec, and today's bosses", function() FM.Toggle("reals") end)
Q:Command("rep", "farm a reputation: the ones with gear for your spec, and how to raise them", function() FM.Toggle("rep") end)
