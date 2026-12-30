-- Everything there is to do on this character (user 2026-12-23: "a page that shows absolutely everything that can be done at 60 to full complete
-- the game on that character, all reps to get exalted with, all quests world wide, all legacy feats to attaint etc etc but obviously a category
-- for just 60 content"). Categories of rows with how much of each is done; the bar at the bottom of the big window's side is all of them
-- together. Only what this character can do counts: no repeatable or seasonal quests, nothing of the other side, and Legacy challenges for
-- other classes or professions are listed but don't count. Worked out a little at a time (thousands of quests), never in a fight.
local Q = Questicus
local L = Q.L
local T, D, QS, P = Q.T, Q.Data, Q.Quests, Q.Planner
local HB, GG, FM, PG, AT = Q.Hub, Q.GearGuide, Q.Farm, Q.ProfGuide, Q.Attune
local K = T.Kit
local CP = {}
Q.Complete = CP
local floor, max, min = math.floor, math.max, math.min
local ICONS = "Interface\\Icons\\"
local TICK = "Interface\\RaidFrame\\ReadyCheck-Ready"
local GREEN = { 0.25, 1, 0.35 }

local function zoneName(m)
  local i = m and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(m)
  return i and i.name or D.db.umap and D.db.umap[m] and D.db.umap[m][1] or "?"
end
local function areaOf(a) local n = not D.ENGLISH and C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(a); if type(n) == "string" and n ~= "" and not Q.Secret(n) then return n end local d = D:Dungeon(a); if d then return d[1] end local r = D.db.area and D.db.area[a]; return r and r[1] or "?" end

-- ------------------------------------------------------------------ the game's achievements (Legacy challenges, exploration)
-- name, done (by any of your characters), icon, text, done by this one; or nil when the game doesn't know it
local function achieved(id)
  if not GetAchievementInfo then return nil end
  local ok, n, name, _, done, _, _, _, desc, _, icon, _, _, mine = pcall(GetAchievementInfo, id)
  if not ok or not n or Q.Secret(name) or Q.Secret(done) then return nil end
  return name, done == true, icon, type(desc) == "string" and not Q.Secret(desc) and desc ~= "" and desc or nil,
    -- (this character's own: a Legacy challenge is done for all of them, a dungeon isn't)
    done == true and (type(mine) ~= "boolean" or Q.Secret(mine) or mine)
end
local function criterion(ach, crit)
  if not GetAchievementCriteriaInfoByID then return nil end
  local ok, name, _, done = pcall(GetAchievementCriteriaInfoByID, ach, crit)
  if not ok or Q.Secret(name) or Q.Secret(done) then return nil end
  return name, done == true
end
-- every criterion of an achievement: { { name, done } }
local function criteria(ach)
  local out = {}
  local ok, n = pcall(GetAchievementNumCriteria or function() return 0 end, ach)
  for i = 1, ok and type(n) == "number" and not Q.Secret(n) and n or 0 do
    local ok2, name, _, done = pcall(GetAchievementCriteriaInfo, ach, i)
    if ok2 and type(name) == "string" and not Q.Secret(name) and not Q.Secret(done) and name ~= "" then out[#out + 1] = { name = name, done = done == true } end
  end
  return out
end
CP.Achieved = achieved

-- the Legacy challenges by the game's own categories
local CLASS = { [15577] = "DRUID", [15578] = "HUNTER", [15579] = "MAGE", [15580] = "PALADIN", [15581] = "PRIEST", [15582] = "ROGUE", [15583] = "SHAMAN",
  [15584] = "WARLOCK", [15585] = "WARRIOR" }
local CRAFT = { [15587] = 171, [15588] = 164, [15589] = 333, [15590] = 202, [15591] = 165, [15592] = 197 }
local GROUP = { [15593] = "Dungeons", [15594] = "Raids", [15596] = "Adventure", [15597] = "PvP ranks", [15598] = "Battleground reputations", [15620] = "Field of Honor" }
local ORDER = { "Your class", "Your professions", "Dungeons", "Raids", "Adventure", "PvP ranks", "Battleground reputations", "Field of Honor", "On other characters" }
local AFTER = { ["Novice"] = 25, ["Experienced"] = 45, ["Master"] = 60 }
local SKILL = { ["Journeyman"] = 150, ["Expert"] = 225, ["Artisan"] = 300 }
local MASTER_OF = { [62046] = { 729, 730 }, [62047] = { 510, 509 }, [62048] = { 889, 890 }, [62049] = { 2798, 2799 } }
local feats
local function legacyList()
  if feats and feats.of == D.db then return feats end
  local by, out = {}, { of = D.db }
  for id, a in pairs(D.db.ach or {}) do
    if type(a[3]) == "string" and a[3]:find("Legacy Point", 1, true) then
      -- (each is there twice, one for the first time on your account: having either is having it)
      local k = a[1] .. "|" .. tostring(a[4])
      if not by[k] then by[k] = { ids = {}, name = a[1], text = a[2], cat = a[4], icon = a[8] }; out[#out + 1] = by[k] end
      table.insert(by[k].ids, id)
    end
  end
  for _, e in ipairs(out) do table.sort(e.ids) end
  table.sort(out, function(a, b) if a.cat ~= b.cat then return a.cat < b.cat end return a.ids[1] < b.ids[1] end)
  feats = out
  return out
end

-- ------------------------------------------------------------------ the categories
-- each: { key, title, icon, build(yield) -> rows }; row = { name, sub, icon, done, total, go = fn, tip, free = listed only, group }
local CATS = {}
local BY = {}
local function cat(key, title, icon, text, build) local e = { key = key, title = title, icon = icon, text = text, build = build }; CATS[#CATS + 1] = e; BY[key] = e end
CP.CATS, CP.BY = CATS, BY

local function quest(id)
  local info = QS:Info(id)
  return info and info.title or D:LocalName("q" .. id) or (D:Quest(id) or {})[1] or "?"
end
CP.Title = quest
local function part(r) return r.total > 0 and min(1, r.done / r.total) or 0 end

-- raids that aren't open in WoW: Forever (their quests can't be done, their drops can't be had), by instance; the PvP halls of each side
local SHUT = { [409] = true, [469] = true, [309] = true, [509] = true, [531] = true, [533] = true }
local HALL = { [449] = "A", [450] = "H" }
-- (an area's name in the client's language)
local function areaName(a)
  local n = C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(a)
  return type(n) == "string" and n ~= "" and not Q.Secret(n) and n or nil
end
local function shutRaid(area) return D.RAID_AREA[area] == true and area ~= 2159 end
-- the zone an area is in, by name in the client's language
local function zoneOfArea(a)
  for _ = 1, 6 do local r = D.db.area and D.db.area[a]; if not r or (r[3] or 0) == 0 then break end a = r[3] end
  local n = areaName(a)
  if n then return n end
  local r = D.db.area and D.db.area[a]
  return r and r[1] or nil
end
-- Dungeon Set 2 has a quest of its own for every class at four of its steps, and the data doesn't say which class: yours, by the first one
local SET2 = { ["An Earnest Proposition"] = 0, ["Just Compensation"] = 1, ["Anthion's Parting Words"] = 2, ["Saving the Best for Last"] = 3 }
local function set2Own(id, name)
  local n = SET2[name]
  if not n then return true end
  local first
  for _, s in ipairs(GG.STEPS) do if s.key == "set2" then first = (s.class[Q.player.faction == "A" and "A" or "H"] or {})[Q.player.class] end end
  return first ~= nil and id == first + n * (first > 90000 and 1 or 16)
end
-- can a quest never be done because all that leads to it is behind a raid that isn't open? What another side does doesn't matter
local dead = {}
local function deadEnd(id)
  if QS.done[id] then return false end
  if dead[id] ~= nil then return dead[id] end
  dead[id] = false                                          -- (the data has a few loops)
  local x = D:QuestExtra(id) or {}
  local bad = type(x[11]) == "number" and shutRaid(x[11])
  local any, open = false, false
  for _, q in ipairs(x[3] or {}) do q = math.abs(q); if D:Quest(q) and QS:CanEverTake(q) then any = true; if not deadEnd(q) then open = true end end end
  if any and not open then bad = true end
  for _, q in ipairs(x[4] or {}) do q = math.abs(q); if D:Quest(q) and QS:CanEverTake(q) and deadEnd(q) then bad = true end end
  dead[id] = bad
  return bad
end
CP.DeadEnd = deadEnd
-- quests by the zone they start in; { [group key] = { name, ids, kind } }
local function questGroups(pause)
  local groups, list = {}, {}
  local function put(key, name, kind, id, map)
    local g = groups[key]
    if g and map and not g.map then g.map = map end
    if not g then g = { key = key, name = name, kind = kind, ids = {}, map = map }; groups[key] = g; list[#list + 1] = g end
    g.ids[#g.ids + 1] = id
  end
  local n = 0
  wipe(dead)
  local did = {}
  for id, q in pairs(D.db.quest or {}) do if SET2[q[1]] and QS.done[id] then did[q[1]] = id end end
  for id, q in pairs(D.db.quest or {}) do
    local kind, area = QS.Counts(id)
    if kind and SET2[q[1]] then
      if did[q[1]] then if did[q[1]] ~= id then kind = nil end elseif not set2Own(id, q[1]) then kind = nil end
    end
    if kind and deadEnd(id) then kind = nil end
    if kind == "dungeon" and shutRaid(area) then kind = nil
    elseif kind == "dungeon" then put("d" .. area, areaOf(area), "dungeon", id)
    elseif kind == "class" then put("class", L["Class quests"], "class", id)
    elseif kind then
      local map
      for _, k in ipairs(D:Givers(id) or {}) do
        local p = D:Points(k)[1]
        if p and p.dungeon then map = -p.dungeon; break end
        map = p and D:MapPos(p)
        if map then break end
      end
      -- (nobody seen at the giver's yet, or an item starts it: the zone it's filed under)
      local sort = (D:QuestExtra(id) or {})[11]
      local zn = not map and type(sort) == "number" and sort > 0 and zoneOfArea(sort) or nil
      if map and map < 0 and shutRaid(-map) then zn = nil
      elseif map and map < 0 then put("d" .. -map, areaOf(-map), "dungeon", id)
      elseif map then put("z" .. zoneName(map), zoneName(map), "zone", id, map)
      elseif zn then put("z" .. zn, zn, "zone", id)
      else put("none", L["Elsewhere"], "zone", id) end
    end
    n = n + 1
    if n % 40 == 0 then pause() end
  end
  for _, g in ipairs(list) do table.sort(g.ids, function(a, b) local x, y = (D:Quest(a) or {})[2] or 0, (D:Quest(b) or {})[2] or 0; if x ~= y then return x < y end return a < b end) end
  return list
end
-- done and all of a list of quests; of quests that shut each other out one counts
local function countQuests(ids)
  local done, all, left = 0, 0, {}
  for _, id in ipairs(ids) do
    if QS.done[id] then done, all = done + 1, all + 1
    else
      local shut = false
      for _, e in ipairs((D:QuestExtra(id) or {})[5] or {}) do if QS.done[e] or (left[e] and e ~= id) then shut = true end end
      if not shut then left[id] = true; all = all + 1 end
    end
  end
  return done, all, left
end
CP.CountQuests = countQuests

local lines
function CP.Lines()
  local t = {}
  for _, p in ipairs(PG.Mine()) do t[#t + 1] = p[1] end
  table.sort(t)
  return table.concat(t, ",")
end
local quests                   -- (the groups: worked out once a session, a new side or class starts over)
cat("sixty", "Level 60", ICONS .. "INV_Chest_Plate16", "What a level 60 does: gear, attunements, the last dungeons, raids and quests.", function(pause)
  local rows = {}
  local pr = Q.Gear.SpecPicked() and GG.Progress() or nil
  -- (items the game still sends: counted again)
  if pr and pr.loading then CP.late = true end
  local function tab(t) return function() HB.Show("gear"); HB.St("gear").tab = t; HB.Refresh() end end
  pause()
  if not pr then rows[#rows + 1] = { name = L["Gear before raids"], sub = L["Pick your spec first"], icon = ICONS .. "INV_Chest_Plate16", done = 0, total = 1, go = tab("plan") } end
  for _, p in ipairs(pr and pr.parts or {}) do
    if p.key == "gear" or p.key == "ench" or p.key == "raid" then
      if p.total > 0 then
      rows[#rows + 1] = { name = L[p.title], icon = p.key == "ench" and ICONS .. "Spell_Holy_GreaterHeal" or p.key == "raid" and ICONS .. "INV_Helmet_24" or ICONS .. "INV_Chest_Plate16",
        done = p.done, total = p.total, go = tab(p.key == "gear" and "pre" or p.key) }
      end
    elseif p.key == "access" or p.key == "quests" then
      for _, r in ipairs(p.rows) do
        rows[#rows + 1] = { name = L[r.step.title], sub = r.free and L["any time"] or nil, icon = r.step.item and select(2, K.ItemLook(r.step.item)) or ICONS .. "INV_Misc_Note_01",
          done = r.done and 1 or 0, total = 1, free = r.free, tip = L[r.step.text], go = tab("plan") }
      end
    end
  end
  pause()
  -- the dungeons for 60s, the raids' bosses
  local dn, all = 0, 0
  for _, e in ipairs(CP.Dungeons()) do if e.sixty then all = all + 1; if e.done then dn = dn + 1 end end end
  if all > 0 then rows[#rows + 1] = { name = L["Level 60 dungeons"], sub = L["the last boss of each"], icon = Q.MEDIA .. "p_portal", done = dn, total = all, cat = "dungeons" } end
  for _, r in ipairs(CP.Raids()) do rows[#rows + 1] = { name = r.name, icon = r.icon, done = r.done, total = r.total, cat = "dungeons" } end
  for _, g in ipairs(quests or {}) do
    if g.map == 2482 then local d, a = countQuests(g.ids); rows[#rows + 1] = { name = L("Quests: %s", g.name), icon = ICONS .. "INV_Misc_Map_01", done = d, total = a, cat = "quests", zone = g.key } end
  end
  return rows
end)
-- not everybody at once: the pirates hate the goblin towns, one centaur clan the other, and Nozdormu's brood waits for a raid that isn't open
local OPPOSED = { [92] = 93, [93] = 92 }
local ASIDE = { [87] = true, [910] = true, [270] = true }
cat("reps", "Reputations", ICONS .. "INV_Misc_Ribbon_01", "Exalted with everybody who'll have you.", function(pause)
  local rows = {}
  for _, e in ipairs(FM.All()) do
    local st, v = FM.Standing(e.fac)
    local need = FM.NEED[7] or 42000
    rows[#rows + 1] = { name = e.name, group = FM.GROUPS[e.group], icon = ICONS .. "INV_Misc_Ribbon_01", done = st == 7 and need or max(0, min(need - 1, v or 0)), total = need, rep = st or 3,
      go = function() HB.St("rep").fac = e.fac; HB.Show("rep") end }
    local r = rows[#rows]
    local o = OPPOSED[e.fac] and select(2, FM.Standing(OPPOSED[e.fac])) or nil
    -- (nothing raises it: it can't be had)
    local none = st ~= 7 and (v or 0) == 0 and #FM.Ways(e.fac) == 0
    if st ~= 7 and (none or ASIDE[e.fac] or o and (o > (v or 0) or o == (v or 0) and e.fac > OPPOSED[e.fac])) then r.free, r.tip = true, L["Listed, but not counted: it doesn't go together with the others, or can't be had yet."] end
    pause()
  end
  return rows
end)
cat("quests", "Quests", "Interface\\GossipFrame\\AvailableQuestIcon", "Every quest in the world this character can do once, by zone.", function(pause)
  if not quests or quests.of ~= CP.Who() then
    local l = questGroups(pause)
    l.of = CP.Who(); quests, lines = l, CP.Lines()
  end
  local rows = {}
  for _, g in ipairs(quests) do
    local d, a, left = countQuests(g.ids)
    if a > 0 then
      rows[#rows + 1] = { name = g.name, group = g.kind == "zone" and "Zones" or g.kind == "class" and "Class quests" or "Dungeons and raids", icon = g.kind == "zone" and ICONS .. "INV_Misc_Map_01" or g.kind == "class" and ICONS .. "INV_Misc_Book_09" or Q.MEDIA .. "p_portal",
        done = d, total = a, zone = g.key, ids = g.ids, left = left }
    end
    pause()
  end
  local O = { ["Zones"] = 1, ["Class quests"] = 2, ["Dungeons and raids"] = 3 }
  table.sort(rows, function(a, b) if a.group ~= b.group then return O[a.group] < O[b.group] end return a.name < b.name end)
  return rows
end)
cat("legacy", "Legacy challenges", ICONS .. "INV_BannerPVP_01", "Each gives a Legacy Point, once for all your characters.", function(pause)
  local rows, mine = {}, {}
  for _, p in ipairs(PG.Mine()) do mine[p[1]] = p[2] end
  for i, e in ipairs(legacyList()) do
    local cls, line = CLASS[e.cat], CRAFT[e.cat]
    local ok = not (cls and cls ~= Q.player.class) and not (line and not mine[line])
    local name, done, icon, text = nil, false, nil, nil
    for _, id in ipairs(e.ids) do local n, d, ic, tx = achieved(id); name, icon, done, text = name or n, icon or ic, done or d or false, text or tx end
    -- (what you can see yourself, should the game not say)
    local first = e.name:match("^(%a+)")
    if ok and cls and (Q.player.level or 1) >= (AFTER[first] or 99) then done = true end
    if ok and line and mine[line] >= (SKILL[first] or 999) then done = true end
    for _, id in ipairs(e.ids) do for _, f in ipairs(MASTER_OF[id] or {}) do if FM.Standing(f) == 7 then done = true end end end
    local d, a = done and 1 or 0, 1
    if not done and GROUP[e.cat] then
      local best
      for _, id in ipairs(e.ids) do
        local n, all = 0, criteria(id)
        for _, x in ipairs(all) do if x.done then n = n + 1 end end
        if #all > 1 and (not best or n > best[1]) then best = { n, #all } end
      end
      if best then d, a = min(best[1], best[2] - 1), best[2] end
    end
    rows[#rows + 1] = { name = name or e.name, sub = text or e.text, icon = icon or e.icon, done = d, total = a, free = not ok, group = ok and (cls and "Your class" or line and "Your professions" or GROUP[e.cat]) or "On other characters",
      cat = GROUP[e.cat] and (e.cat == 15593 or e.cat == 15594) and "dungeons" or nil }
    if i % 10 == 0 then pause() end
  end
  local at = {}; for i, g in ipairs(ORDER) do at[g] = i end
  for i, r in ipairs(rows) do r.i = i end
  table.sort(rows, function(a, b) local x, y = at[a.group] or 99, at[b.group] or 99; if x ~= y then return x < y end return a.i < b.i end)
  return rows
end)

-- the dungeons of the Spelunker challenges: { name, map, done, sixty }
local SIXTY = { ["Blackrock Depths"] = 1, ["Lower Blackrock Spire"] = 1, ["Upper Blackrock Spire"] = 1, ["Scholomance"] = 1, ["Stratholme: Live"] = 1, ["Stratholme: Dead"] = 1,
  ["Dire Maul: East"] = 1, ["Dire Maul: North"] = 1, ["Dire Maul: West"] = 1, ["Blackmaw Hold"] = 1, ["The Shaper's Terrace"] = 1 }
function CP.Dungeons()
  local out = {}
  for map, c in pairs(D.db.legacy and D.db.legacy.completion or {}) do
    for _, d in pairs(c.dungeons or {}) do
      local e = { name = d.name, map = map, done = false, sixty = SIXTY[d.name] ~= nil, ach = 0 }
      for _, r in pairs(d.refs or {}) do
        local n, ok = criterion(r[1], r[2])
        if n and n ~= "" and not D.ENGLISH then e.name = n end
        e.done = e.done or ok or select(5, achieved(r[1])) or false
        e.ach = max(e.ach, r[1])
      end
      out[#out + 1] = e
    end
  end
  table.sort(out, function(a, b) if a.ach ~= b.ach then return a.ach < b.ach end return a.name < b.name end)
  return out
end
-- { name, icon, done, total, bosses = { { name, done } } }
local RAIDS = { { "Onyxia's Lair", { 684, 64030 }, 1, ICONS .. "INV_Misc_Head_Dragon_01", 2159 }, { "Barrow Deeps", { 62035, 64020 }, 8, ICONS .. "INV_Misc_Head_Dragon_Green", 16871 }, { "Hyjal Summit", { 62034, 64019 }, 13, ICONS .. "INV_Misc_Head_Dragon_Bronze", 3606 } }
function CP.Raids()
  local out = {}
  for _, r in ipairs(RAIDS) do
    local all, any = {}, false
    for _, id in ipairs(r[2]) do
      local l = criteria(id)
      if #l > #all then all = l end
      for i, x in ipairs(l) do if x.done and all[i] and all[i].name == x.name then all[i].done = true end end
      any = any or select(5, achieved(id)) or false
    end
    local n = 0
    for _, x in ipairs(all) do if x.done or any then x.done = true; n = n + 1 end end
    local total = max(r[3], #all)
    out[#out + 1] = { name = areaName(r[5]) or r[1], icon = r[4], done = any and total or n, total = total, bosses = r[3] > 1 and all or {}, area = r[5] }
  end
  return out
end
local STEP = { [62031] = "Levels 15 to 25", [62032] = "Levels 26 to 45", [62033] = "Levels 46 to 60", [64016] = "Levels 15 to 25", [64017] = "Levels 26 to 45", [64018] = "Levels 46 to 60" }
cat("dungeons", "Dungeons and raids", Q.MEDIA .. "p_portal", "The last boss of every dungeon and every boss of the raids, once.", function(pause)
  local rows = {}
  for _, e in ipairs(CP.Dungeons()) do
    rows[#rows + 1] = { name = e.name, sub = zoneName(e.map), group = STEP[e.ach] or "Dungeons", icon = Q.MEDIA .. "p_portal", done = e.done and 1 or 0, total = 1, go = function() HB.Show("dungeons") end }
  end
  pause()
  for _, r in ipairs(CP.Raids()) do
    -- (the arrow to its entrance)
    local there = #D:Entrance(r.area) > 0
    local go = there and function() if HB.LeadTo(r.area, r.name) then HB.Say(L("The arrow leads you to %s.", r.name)) end end or nil
    local tip = there and L["Click: lead me there"] or nil
    if #r.bosses == 0 then rows[#rows + 1] = { name = r.name, group = "Raids", icon = r.icon, done = r.done, total = r.total, go = go, tip = tip }
    else for _, b in ipairs(r.bosses) do rows[#rows + 1] = { name = b.name, sub = r.name, group = "Raids", icon = r.icon, done = b.done and 1 or 0, total = 1, go = go, tip = tip } end end
  end
  return rows
end)
cat("explore", "Exploration", ICONS .. "INV_Misc_Spyglass_03", "Every area of every zone uncovered on your map.", function(pause)
  local rows = {}
  for map, l in pairs(D.db.legacy and D.db.legacy.zones or {}) do
    local all, seen = 0, {}
    for _, e in ipairs(l) do if e.kind == "explore" and e.key and e.x and not seen[e.key] then seen[e.key] = true; all = all + 1 end end
    if all > 0 then
      local missing, had = {}, {}
      for _, m in ipairs(P.ExploreTargets(map)) do if not had[m.key] then had[m.key] = true; missing[#missing + 1] = m end end
      rows[#rows + 1] = { name = zoneName(map), icon = ICONS .. "INV_Misc_Map_01", done = max(0, all - #missing - (P.ExploreTargets(map).blind or 0)), total = all, missing = missing }
    end
    pause()
  end
  table.sort(rows, function(a, b) return a.name < b.name end)
  return rows
end)
-- the towers of the Eastern Plaguelands and the keeps in Alterac Valley: not flight masters you learn for yourself, as far as is known
local TOWERS = { [59] = true, [60] = true, [84] = true, [85] = true, [86] = true, [87] = true }
cat("flights", "Flight paths", ICONS .. "Ability_Mount_Wyvern_01", "Every flight master of your side.", function()
  local rows = {}
  for _, e in ipairs(Q.Flight:All()) do
    rows[#rows + 1] = { name = e.n.name, icon = ICONS .. "Ability_Mount_Wyvern_01", done = e.known and 1 or 0, total = 1, free = not e.known and TOWERS[e.n.id], point = not e.known and e.n or nil }
  end
  table.sort(rows, function(a, b) return a.name < b.name end)
  return rows
end)
local PICT = { [129] = "Spell_Holy_SealOfSacrifice", [164] = "Trade_BlackSmithing", [165] = "INV_Misc_ArmorKit_17", [171] = "Trade_Alchemy", [182] = "Spell_Nature_NatureTouchGrow", [185] = "INV_Misc_Food_15",
  [186] = "Trade_Mining", [197] = "Trade_Tailoring", [202] = "Trade_Engineering", [333] = "Trade_Engraving", [356] = "Trade_Fishing", [393] = "INV_Misc_Pelt_Wolf_01" }
CP.PICT = PICT
cat("prof", "Professions", ICONS .. "Trade_BlackSmithing", "Yours, cooking, fishing and first aid to 300.", function()
  local rows, had = {}, {}
  local function add(line, skill)
    if had[line] then return end
    had[line] = true
    rows[#rows + 1] = { name = L[PG.NAME[line] or "Fishing"], icon = ICONS .. (PICT[line] or "Trade_BlackSmithing"), done = min(300, skill or 0), total = 300, go = PG.NAME[line] and function() HB.Show("prof", line) end or nil }
  end
  for _, p in ipairs(PG.Mine()) do add(p[1], p[2]) end
  local skills = QS.Skills() or {}
  for _, line in ipairs({ 185, 356, 129 }) do add(line, tonumber(skills[line]) or 0) end
  return rows
end)
cat("attune", "Attunements and keys", ICONS .. "INV_Misc_Key_13", "What opens the raids and dungeons.", function(pause)
  local rows = {}
  for _, e in ipairs(AT.LIST) do
    if e.open ~= false and not e.free then
      local a = AT.Get(e)
      local n = max(1, a.total or 1)
      rows[#rows + 1] = { name = e.item and Q.GetItemInfo(e.item) or e.what or e.name, sub = areaOf(e.zone) ~= "?" and areaOf(e.zone) or e.name, icon = e.icon and select(2, K.ItemLook(e.icon)) or ICONS .. "INV_Misc_Key_13", done = a.all and n or min(n - 1, a.done or 0), total = n,
        go = function() HB.Show("attune", e.key) end }
    end
    pause()
  end
  return rows
end)
-- can this character get it: a quest of yours, or somebody or something with a known spot that isn't the other side's or behind a shut raid
local function gettable(item)
  local other = Q.player.faction == "A" and "H" or "A"
  for _, s in ipairs(Q.Collectibles.Sources(item)) do
    if s.kind == "quest" then return true end
    local npc = s.key:sub(1, 1) == "c" and tonumber(s.key:sub(2))
    local f = npc and D:Faction(npc)
    if f ~= other then
      local p = D:Points(s.key)[1]
      if p and not (p.dungeon and shutRaid(p.dungeon)) and not SHUT[p.i] and HALL[p.i] ~= other then return true end
    end
  end
  return false
end
local function kind(key, title, icon, text, go, know)
  cat(key, title, icon, text, function(pause)
    local rows = {}
    for i, e in ipairs(Q.Collectibles.Entries(key)) do
      -- (only what there's a way to get)
      if e.done or not know or gettable(e.item) then
        rows[#rows + 1] = { name = e.name, sub = e.sub or know and not e.done and Q.Collectibles.SourceText(e.item) or nil, icon = e.icon or e.item and select(2, K.ItemLook(e.item)) or icon, item = e.item, done = e.done and 1 or 0, total = 1, go = go(e) }
      end
      if i % 5 == 0 then pause() end
    end
    table.sort(rows, function(a, b) return a.name < b.name end)
    return rows
  end)
end
local function track() return function() Q.Collectibles:Show() end end
cat("secrets", "Secrets", ICONS .. "INV_Misc_Book_11", "Hidden quests, bags, pets and toys.", function(pause)
  local rows, S = {}, Q.Secrets
  for _, e in ipairs(S.LIST) do
    local ok, why = S.Can(e)
    local done = S.EntryDone(e)
    if (ok or done) and e.route ~= "notes" then
      rows[#rows + 1] = { name = L[e.name], sub = not done and (why or L[e.reward]) or nil, icon = S.Icon(e) or ICONS .. "INV_Misc_Book_11", item = e.got, done = done and 1 or 0, total = 1, go = function() HB.Show("secrets") end }
    end
    pause()
  end
  table.sort(rows, function(a, b) return a.name < b.name end)
  return rows
end)
cat("books", "Library books", ICONS .. "INV_Misc_Book_09", "Books lying around the world, for your side's librarian.", function(pause)
  local rows = {}
  for _, b in ipairs(Q.Books.List()) do
    if QS:CanEverTake(b.quest) then
      local p = D:Points(b.obj)[1]
      local done = Q.Books.Done(b)
      local where = p and (p.dungeon and areaOf(p.dungeon) or D:MapPos(p) and zoneName(D:MapPos(p))) or nil
      rows[#rows + 1] = { name = (K.ItemLook(b.item)), sub = not done and (Q.Books.Carried(b) and L["in your bags"] or Q.Books.Banked(b) and L["in the bank"] or where) or nil, icon = select(2, K.ItemLook(b.item)), item = b.item,
        done = done and 1 or 0, total = 1, point = not done and p and not p.dungeon and p or nil }
    end
    pause()
  end
  table.sort(rows, function(a, b) return a.name < b.name end)
  return rows
end)
kind("pets", "Companions", ICONS .. "INV_Box_PetCarrier_01", "Little friends that follow you.", track, true)
kind("mounts", "Mounts", ICONS .. "Ability_Mount_RidingHorse", "Everything you could ride.", track, true)
kind("toys", "Toys", ICONS .. "INV_Misc_Gift_02", "Fun things that stay in your toy box.", track, true)

-- ------------------------------------------------------------------ working it out, a bit at a time
function CP.Who() return (Q.player.class or "") .. (Q.player.faction or "") .. tostring(Q.player.race) end
local result                   -- { [key] = { rows, done, total, part } , part = all of it }
local job, stale, from = nil, true, 0
local runner = Q.Worker()
runner:Hide()
local BUDGET = 3               -- (ms a frame)
local clock = debugprofilestop or function() return (GetTime and GetTime() or 0) * 1000 end
local at, broken = nil, {}
local function sum(rows)
  local d, a, p = 0, 0, 0
  for _, r in ipairs(rows) do if not r.free then a = a + 1; p = p + part(r); if r.done >= r.total then d = d + 1 end end end
  return d, a, a > 0 and p / a or nil
end
local function work()
  local out = {}
  -- (the quests first: level 60 shows Mount Hyjal's)
  local order = { BY.quests }
  for _, c in ipairs(CATS) do if c ~= BY.quests then order[#order + 1] = c end end
  for _, c in ipairs(order) do
    -- (no pcall: Lua 5.1 can't wait inside one. One that breaks is left out and the rest counted again, see the runner)
    at = c.key
    local rows = broken[c.key] and (GetTime() - broken[c.key]) < 300 and {} or c.build(CP.pause)
    local r = { rows = rows }
    r.done, r.total, r.part = sum(rows)
    -- (quests are counted one by one, not by zone)
    if c.key == "quests" then
      local d, a = 0, 0
      for _, x in ipairs(rows) do d, a = d + x.done, a + x.total end
      r.done, r.total, r.part = d, a, a > 0 and d / a or nil
    end
    out[c.key] = r
    coroutine.yield()
  end
  local p, n = 0, 0
  for _, c in ipairs(CATS) do local x = out[c.key].part; if x then p, n = p + x, n + 1 end end
  out.part = n > 0 and p / n or 0
  out.who = CP.Who()
  return out
end
function CP.pause() if clock() - from > BUDGET then coroutine.yield() end end
runner:SetScript("OnUpdate", function(s)
  if InCombatLockdown and InCombatLockdown() then return end
  if not job then s:Hide() return end
  from = clock()
  local ok, r = coroutine.resume(job)
  if not ok then
    Q:Debug("complete " .. tostring(at) .. ": " .. tostring(r))
    if CP.OnError then CP.OnError(at, r) end
    if not at or broken[at] and GetTime() - broken[at] < 300 then job = nil; s:Hide() return end
    broken[at] = GetTime()
    job = coroutine.create(work)
    return
  end
  if coroutine.status(job) == "dead" then
    job, result = nil, r
    s:Hide()
    if CP.late then CP.late, stale = nil, true end
    if stale then CP.Soon() end
    HB.Soon()
    if Q.Guide then Q.Guide:Refresh() end
  end
end)
CP.Runner = runner
-- counts again soon, when somebody wants to know
local wanted = false
function CP.Soon()
  if not wanted then stale = true return end
  Q.Throttle("complete", 4, function()
    if job then stale = true return end
    stale = false
    job = coroutine.create(work)
    runner:Show()
  end)
end
function CP.Get()
  if not (D:Ready() and Q.char and Q.char.surveyDone) then return nil end
  if result and result.who ~= CP.Who() then result, quests = nil, nil; stale = true end
  -- (not right after logging in, unless you look at the page)
  if not result and not HB.Shown("all") and GetTime() < CP.born + 15 then Q.Throttle("completefirst", 16, function() if Q.Guide then Q.Guide:Refresh() end end) return nil end
  if stale and not job then wanted = true; if result then CP.Soon() else stale = false; job = coroutine.create(work); runner:Show() end end
  return result
end
CP.born = GetTime()
Q:On("PLAYER_LOGIN", function() CP.born = GetTime() end)
-- another profession: its quests count as well (lines: the ones the quests were grouped with)
Q:On("SKILL_LINES_CHANGED", function()
  local s = CP.Lines()
  if lines ~= s and quests then quests = nil; stale = true end
  lines = s
end)
function CP.Part() local r = CP.Get(); return r and r.part or nil end
for _, e in ipairs({ "QC_QUESTS_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "UPDATE_FACTION", "ACHIEVEMENT_EARNED", "CRITERIA_UPDATE", "SKILL_LINES_CHANGED", "MAP_EXPLORATION_UPDATED", "NEW_PET_ADDED", "NEW_MOUNT_ADDED",
  "NEW_TOY_ADDED", "TAXIMAP_OPENED", "QC_PREFS_CHANGED", "PLAYER_LEVEL_UP" }) do Q:On(e, function() stale = true; if result then Q.Throttle("completeask", 20, function() if stale and (HB.Shown() or (Q.player.level or 1) >= 60) then wanted = true; CP.Soon() end end) end end) end

-- ------------------------------------------------------------------ the page
local STAND = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
local MOST = 150
local function lead(p, name)
  if GG.WayTo(p, name) then HB.Say(L("The arrow leads you to %s.", name)) else Q:Print(L["EverArrow can't show the way there."]) end
end
local function nearest(list)
  local l = {}
  for _, m in ipairs(list) do if m.point then l[#l + 1] = { p = m.point, m = m } end end
  local e = Q.Planner.NearestOfList(l)
  return e and e.m or list[1]
end
local function questRow(c, y, w, id)
  local q, info = D:Quest(id) or {}, QS:Info(id)
  local done, log = QS.done[id], QS.log[id]
  local why = not done and not log and QS.RepBlock(id, info and info.givers) or nil
  local lv = (Q.player.level or 1) < (q[3] or 1) and L("needs level %d", q[3]) or nil
  local g = (D:Givers(id) or {})[1]
  c:Card(0, y, w, 30, { flat = done, sel = Q.char.focus == id, fn = not done and function()
    -- (left out by your settings: a quest you pick yourself is done all the same)
    if not QS:Info(id) and not QS.log[id] then HB.Say(L["Your settings keep this kind of quest out of the route (page Your guide)."], 6) return end
    GG.Focus(id); HB.Soon()
  end or nil, tip = { quest(id), done and L["done"] or log and L["in your log"] or why or lv or g and L("From: %s", D:Name(g)) or false, not done and L["Click: the route goes there first"] or false } })
  if done then c:Icon(10, y + 7, 16, TICK) else c:Icon(9, y + 6, 18, log and "Interface\\GossipFrame\\ActiveQuestIcon" or "Interface\\GossipFrame\\AvailableQuestIcon", nil, { grey = why ~= nil or lv ~= nil }) end
  c:Text(36, y + 8, w - 250, quest(id), 13, done and "dim" or log and "gold" or "text")
  c:Text(w - 10, y + 9, 190, done and L["done"] or log and L["in your log"] or why or lv or L("level %d", q[2] or q[3] or 1), 12, log and "accent" or "dim", { right = true })
  return y + 33
end
local function drawRows(c, w, y, rows, st, ofRep)
  local group, n, hidden = nil, 0, 0
  for _, r in ipairs(rows) do
    local full = r.done >= r.total
    if full and not st.all then hidden = hidden + 1
    elseif n < MOST then
      n = n + 1
      if r.group ~= group then group = r.group; if group then c:Text(2, y + 6, w, L[group], 12, "accent"); y = y + 26 end end
      local fn = r.go
      if r.zone and r.ids then fn = function() st.zone = r.zone; HB.canvasTop(); HB.Refresh() end
      elseif r.cat then fn = function() st.pick, st.zone = r.cat, r.zone; HB.canvasTop(); HB.Refresh() end
      elseif r.missing and #r.missing > 0 then fn = function() local m = nearest(r.missing); lead(m.point, m.name) end
      elseif r.point then fn = function() lead(r.point, r.name) end end
      local tip = { r.name, r.sub or false, r.tip or false }
      if r.missing and #r.missing > 0 then
        for i = 1, min(12, #r.missing) do tip[#tip + 1] = r.missing[i].name end
        if #r.missing > 12 then tip[#tip + 1] = "+" .. #r.missing - 12 end
        tip[#tip + 1] = L["Click: lead me to the nearest"]
      elseif r.point then tip[#tip + 1] = L["Click: lead me there"] end
      local two = r.sub ~= nil
      local h = two and 42 or 32
      c:Card(0, y, w, h, { flat = full, item = r.item, fn = fn, tip = tip })
      if full then c:Icon(9, y + floor((h - 18) / 2), 18, TICK) else c:Icon(7, y + floor((h - 24) / 2), 24, r.icon, r.zone == nil and not (type(r.icon) == "string" and r.icon:find("Gossip")) and true or nil, { grey = r.free }) end
      local bar = r.total > 1
      local right = full and L["done"] or r.rep and L[STAND[r.rep + 1]] or bar and L("%d of %d", r.done, r.total) or ""
      c:Text(42, y + (two and 6 or 9), w - 42 - (bar and 230 or 100), r.name, 13, full and "dim" or r.free and "dim" or "text")
      if two then c:Text(42, y + 23, w - 42 - (bar and 230 or 100), r.sub, 12, "dim") end
      if bar and not full then c:Bar(w - 218, y + floor(h / 2) - 3, 110, r.done / r.total, 6, "accent") end
      c:Text(w - 10, y + floor(h / 2) - 6, 92, right, 12, full and "good" or "dim", { right = true })
      y = y + h + 3
    end
  end
  if n == 0 then c:Text(4, y + 8, w - 8, #rows > 0 and L["All done here."] or L["Nothing to show here."], 13, #rows > 0 and "good" or "dim"); y = y + 32 end
  if n >= MOST and #rows - hidden > n then c:Text(4, y + 4, w, L("and %d more", #rows - hidden - n), 12, "dim"); y = y + 24 end
  return y
end
HB.Page({ key = "all", order = 1.5, title = "Completion", icon = ICONS .. "INV_Crown_01", split = 268, head = 66, enter = function(key)
  local st = HB.St("all")
  if type(key) == "string" and BY[key] then st.pick, st.zone = key, nil end
end, draw = function(c, w, _, s, sw, top)
  local st = HB.St("all")
  local r = CP.Get()
  local tw = HB.W - HB.NAV - 36
  top:Text(0, 2, tw - 190, L["Everything there is to do"], 18, "accent")
  top:Text(0, 26, tw - 190, L["On this character. The bar is all categories together, each counting the same."], 12, "dim")
  if not r then c:Text(4, 8, w, L["Counting: every quest, reputation and challenge. A few seconds..."], 13, "dim"); return 40, 1 end
  top:Text(tw, 2, 180, floor(r.part * 100) .. "%", 18, "gold", { right = true })
  top:Bar(tw - 180, 30, 180, r.part, 8, "accent")
  local pick = BY[st.pick] or BY.sixty
  local yy = 0
  for _, e in ipairs(CATS) do
    local x = r[e.key]
    if x and #x.rows > 0 then
      local full = x.part and x.part >= 1
      s:Card(0, yy, sw, 44, { sel = e == pick, line = full and GREEN or nil, fn = function() st.pick, st.zone = e.key, nil; HB.canvasTop(); HB.Refresh() end })
      s:Icon(8, yy + 8, 28, e.icon, not e.icon:find("Gossip") and true or nil)
      s:Text(46, yy + 6, sw - 130, L[e.title], 13, e == pick and "gold" or "text")
      if full then s:Icon(sw - 27, yy + 6, 16, TICK) else s:Text(sw - 10, yy + 7, 76, L("%d of %d", x.done, x.total), 12, "dim", { right = true }) end
      s:Bar(46, yy + 29, sw - 56, x.part or 0, 5, full and "good" or "accent")
      yy = yy + 47
    end
  end
  local x = r[pick.key]
  local zone
  if st.zone then for _, q in ipairs(r.quests.rows) do if q.zone == st.zone then zone = q end end end
  if pick.key ~= "quests" then zone = nil end
  -- the head: what it is, how far, what's shown
  c:Text(2, 4, w - 190, zone and zone.name or L[pick.title], 16, "gold")
  local _, th = c:Text(2, 26, w - 190, zone and L("%d of %d", zone.done, zone.total) or L[pick.text], 12, "dim", { wrap = true, lines = 2 })
  local bx = w - c:Button(w, 6, 0, 24, st.all and L["Only what's left"] or L["Show all"], function() st.all = not st.all or nil; HB.Refresh() end, { right = true }) - 6
  if zone then c:Button(bx, 6, 0, 24, L["Back"], function() st.zone = nil; HB.canvasTop(); HB.Refresh() end, { right = true }) end
  local y = 26 + max(14, min(34, th)) + 10
  if zone then
    local n, more = 0, 0
    -- (what you have first)
    for pass = 1, 2 do
      for _, id in ipairs(zone.ids) do
        local log = QS.log[id] ~= nil
        if (QS.done[id] and st.all or zone.left[id]) and (pass == 1) == log then
          if n < MOST then n = n + 1; y = questRow(c, y, w, id) else more = more + 1 end
        end
      end
    end
    if n == 0 then c:Text(4, y + 8, w - 8, L["All done here."], 13, "good"); y = y + 32 end
    if more > 0 then c:Text(4, y + 4, w, L("and %d more", more), 12, "dim"); y = y + 24 end
  else y = drawRows(c, w, y, x and x.rows or {}, st) end
  return y + 6, yy
end })
Q:Command("all", "everything there is to do on this character, and how much of it is done", function() HB.Show("all") end)
