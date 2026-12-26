-- The endgame plan (user 2026-12-26: "FOr the level 60 bit it should be more tailored to endgame, attunements should be an option 100%, starting
-- the dungeon set 2 quests for the 0.5 gear upgrades, stuff like that"): what you want to work on, in your order, from level 55 on. What is
-- left of each goal comes from the guide that knows it (Attune, GearGuide, Farm, ProfGuide, Complete); this file only puts it together:
-- EG.Rows(goal) = your plan, EG.Today() = the runs that serve most of your goals. The page: HubEnd.lua. The questions: Setup.lua, Ask.lua.
local Q = Questicus
local L = Q.L
local D = Q.Data
local P, QS, GG, FM = Q.Planner, Q.Quests, Q.GearGuide, Q.Farm
local EG = {}
Q.End = EG
local max, min, floor = math.max, math.min, math.floor
local ICONS = "Interface\\Icons\\"

EG.LEAST = 55
EG.GOALS = {
  { "keys", "Attunements and keys", "Raid doors and dungeon doors", ICONS .. "INV_Misc_Key_13" },
  { "set2", "Dungeon Set 2", "Your class set, upgraded", ICONS .. "INV_Bracer_07" },
  { "gear", "Gear for raids", "The best for your spec, slot by slot", ICONS .. "INV_Chest_Plate16" },
  { "reals", "Farm Reals", "Rings, cloaks, belts and trinkets", ICONS .. "INV_Misc_Coin_16" },
  { "rep", "Reputation", "With gear for your spec first", ICONS .. "INV_Misc_Ribbon_01" },
  { "gold", "Gold and professions", "The weekly quest, farming, 300", ICONS .. "INV_Misc_Coin_02" },
  { "raids", "Raids", "What's open and what it takes", ICONS .. "INV_Misc_Head_Dragon_01" },
  { "all", "Finish everything", "Quests, secrets, books, dungeons", ICONS .. "INV_Crown_01" },
}
EG.BY = {}
for i, g in ipairs(EG.GOALS) do EG.BY[g[1]] = { key = g[1], title = g[2], text = g[3], icon = g[4], i = i } end

-- ------------------------------------------------------------------ what you picked
-- Q.char.goals = { "keys", "set2" ... } first pick first (nil: never asked); Q.char.goalOnly = "ony": of the keys only Onyxia's
local function level() return Q.player and Q.player.level or 1 end
function EG.List()
  local g = Q.char and Q.char.goals
  if type(g) ~= "table" then return {} end
  -- (one that isn't a goal - damaged, or from a later version - is left out for good)
  for i = #g, 1, -1 do if not EG.BY[g[i]] then table.remove(g, i) end end
  return g
end
function EG.Has(key) for i, k in ipairs(EG.List()) do if k == key then return i end end end
function EG.On() return level() >= EG.LEAST and #EG.List() > 0 end
local cache = {}
function EG.Forget() cache = {} end
-- goals whose quests the route takes along
local ROUTE = { keys = true, set2 = true }
function EG.Changed(route)
  EG.Forget()
  -- (at 60 the menu stands still until you pick: nothing to work out)
  if route and not P.Idle() and P.ModeChanged then P:ModeChanged() end
  Q:Send("QC_GOALS")
  if Q.Guide then Q.Guide:Refresh() end
end
function EG.Set(key, on)
  local l, out = EG.List(), {}
  if (EG.Has(key) ~= nil) == (on and true or false) or not EG.BY[key] then return end
  for _, k in ipairs(l) do if k ~= key and EG.BY[k] then out[#out + 1] = k end end
  if on then out[#out + 1] = key end
  Q.char.goals = out
  if key == "keys" then Q.char.goalOnly = nil end
  EG.Changed(ROUTE[key])
end
for _, e in ipairs({ "QC_QUESTS_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "UPDATE_FACTION", "SKILL_LINES_CHANGED", "PLAYER_LEVEL_UP", "QC_PREFS_CHANGED", "QC_RUN_CHANGED" }) do Q:On(e, EG.Forget) end
local function kept(key, fn)
  local e, now = cache[key], GetTime and GetTime() or 0
  if e and now - e[1] < 20 and now >= e[1] then return e[2] end
  local v = fn()
  -- (names or counts still on their way: worked out again next time)
  if not (type(v) == "table" and v.loading) then cache[key] = { now, v } end
  return v
end

-- ------------------------------------------------------------------ small things
local function areaName(a) local ok, n = pcall(GG.AreaName, a); return ok and type(n) == "string" and n ~= "" and n or (D:Dungeon(a) or {})[1] or "?" end
local function dungeonOf(id) local i = QS:Info(id); local a = i and i.dungeon; return type(a) == "number" and a or nil end
local function questName(id) return Q.ProfGuide.QuestName(id) or (QS:Info(id) or {}).title or "?" end
local function lead(id) return function() GG.Focus(id) end end
EG.AreaName = areaName

-- ------------------------------------------------------------------ Dungeon Set 2
-- its quests are one per class, told apart only by the pieces they ask for: { An Earnest Proposition, Just Compensation, Saving the Best for Last }
local SET2 = {
  A = { DRUID = { 84147, 84163, 84195 }, HUNTER = { 84148, 84164, 84196 }, MAGE = { 84149, 84165, 84197 }, PALADIN = { 84150, 84166, 84198 }, PRIEST = { 84151, 84167, 84199 },
    ROGUE = { 84152, 84168, 84200 }, WARLOCK = { 84153, 84169, 84201 }, WARRIOR = { 84154, 84170, 84202 }, SHAMAN = { 97447, 97448, 97450 } },
  H = { DRUID = { 84155, 84171, 84203 }, HUNTER = { 84156, 84172, 84204 }, MAGE = { 84157, 84173, 84205 }, PRIEST = { 84158, 84174, 84206 }, ROGUE = { 84159, 84175, 84207 },
    SHAMAN = { 84160, 84176, 84208 }, WARLOCK = { 84161, 84177, 84209 }, WARRIOR = { 84162, 84178, 84210 }, PALADIN = { 97411, 97412, 97414 } },
}
local DAWN, HONORED, EXALTED = 529, 5, 7
function EG.Set2() return (SET2[Q.Attune.Side()] or {})[Q.player.class or ""] end
-- the bracers it begins with
function EG.Bracers()
  local q = EG.Set2()
  local x = q and D:QuestExtra(q[1])
  local it = x and type(x[10]) == "table" and x[10][1]
  if type(it) == "table" then it = it[1] end
  return type(it) == "number" and it or nil
end
-- the quest its next part ends with; nil: all done, or not for you
function EG.Set2Next()
  local q = EG.Set2()
  for i, id in ipairs(q or {}) do if not QS.done[id] then return id, i end end
end
-- the quest of a chain you are at: in your log, else the first you can take
local function stepOf(goal)
  local first
  for id in pairs(P.NeedChain(goal) or {}) do
    if QS.log[id] then return id end
    if QS:Available(id) and (not first or id < first) then first = id end
  end
  return first or goal
end

-- ------------------------------------------------------------------ the route takes them along
-- every quest still needed for the goals "keys" and "set2": no setting keeps them off the route, and they are worth more (Planner.lua)
local CHAINS = { "ony", "ubrs", "scholo", "brd" }
function EG.RouteSet()
  if not EG.On() then return nil end
  local set = {}
  if EG.Has("keys") then
    for _, k in ipairs(CHAINS) do
      local e = Q.Attune.ByKey(k)
      local goal = e and e.goal and e.goal[Q.Attune.Side()]
      if goal and (not Q.char.goalOnly or Q.char.goalOnly == k) and not QS.done[goal] and not (e.item and GG.Have(e.item)) then P.NeedChain(goal, set) end
    end
  end
  if EG.Has("set2") then local id = EG.Set2Next(); if id then P.NeedChain(id, set) end end
  return next(set) and set or nil
end

-- ------------------------------------------------------------------ your plan
-- a row: { title, sub, note, icon, done, areas = { [dungeon] = true }, go = what a click does, word = on its button, page = opens its own page }
local ORDER = { "ony", "ubrs", "bd", "scholo", "strat", "dm", "brd" }
local ROWS = {}
function ROWS.keys()
  local out = {}
  for _, k in ipairs(ORDER) do
    if not Q.char.goalOnly or Q.char.goalOnly == k then
      local e = Q.Attune.ByKey(k)
      local a = Q.Attune.Get(e)
      local r = { title = Q.Hub.PlaceOf(e), sub = Q.Hub.WhatOf(e), icon = e.icon, item = e.icon, done = a.all, areas = {}, page = function() Q.Hub.Show("attune", k) end, raid = e.raid }
      local n = a.next
      if not a.all then
        for _, row in ipairs(a.rows) do
          for _, x in ipairs(row) do
            if x.state ~= "done" then
              local d = x.kind == "quest" and dungeonOf(x.id) or x.step and x.step.area
              if d and D:Dungeon(d) then r.areas[d] = true end
            end
          end
        end
        if n and n.kind == "quest" then
          r.note, r.quest = questName(n.id), n.id
          r.go = function() Q.Hub.GoQuest(a.goal, n) end
          r.word = L["Lead me through it"]
        elseif n and n.step then
          r.note = L[n.step.title]
          if n.step.area or n.step.npc or n.step.rep or n.step.keys then r.go, r.word = function() Q.Hub.LeadHand(n.step) end, L["Lead me there"] end
        end
        if a.total > 0 then r.part = L("%d of %d", a.done, a.total) end
      end
      out[#out + 1] = r
    end
  end
  return out
end
function ROWS.set2()
  local q = EG.Set2()
  if not q then return {} end
  local out = {}
  local it = EG.Bracers()
  local begun = QS.done[q[1]] or QS.log[q[1]]
  if it then
    out[1] = { title = L["Get the bracers"], sub = L["Of your class' first set"], note = GG.Name(it), item = it, icon = it, done = begun or GG.Have(it) or false, areas = {}, word = L["Lead me"], go = function() GG.Go(it) end }
    if not out[1].done then for _, s in ipairs((GG.Item(it) or {}).src or {}) do if s[1] == "d" and (s[3] or 0) > 0 and D:Dungeon(s[3]) then out[1].areas[s[3]] = true end end end
  end
  local names = { "The first upgrade", "The next pieces", "The last pieces" }
  local nxt = EG.Set2Next()
  for i, id in ipairs(q) do
    local r = { title = questName(id), sub = L[names[i]], icon = "Interface\\GossipFrame\\AvailableQuestIcon", flat = true, done = QS.done[id] or false, areas = {} }
    if id == nxt then
      local step = stepOf(id)
      r.quest, r.word, r.go = step, L["Lead me"], lead(id)
      if step ~= id then r.note = questName(step) end
      local d = dungeonOf(step)
      if d and D:Dungeon(d) then r.areas[d] = true end
    end
    out[#out + 1] = r
    if i == 1 then
      local go, st = FM.ToGo(DAWN, HONORED)
      out[#out + 1] = { title = FM.FacName(DAWN) .. ": " .. L["Honored"], sub = L["For the last pieces"], icon = ICONS .. "INV_Jewelry_Talisman_07", done = go <= 0, note = go > 0 and L("%s to go", FM.Num(go)) or nil, areas = go > 0 and { [2057] = true, [2017] = true } or {},
        word = L["Farm rep"], go = function() FM.Rep(DAWN, HONORED) end }
    end
  end
  return out
end
function ROWS.gear()
  if not Q.Gear.SpecPicked() then return { { title = L["Which spec are you playing?"], sub = L["You pick it, I don't guess."], icon = ICONS .. "INV_Misc_Book_11", areas = {}, word = L["Pick it"], go = function() Q.Hub.Show("gear") end } } end
  local out = {}
  local l, loading = GG.Dungeons(5)
  for _, d in ipairs(l) do
    local names = {}
    for i = 1, min(3, #d.items) do names[i] = GG.Name(d.items[i]) end
    out[#out + 1] = { title = areaName(d.area), sub = #d.items == 1 and L["1 upgrade for you"] or L("%d upgrades for you", #d.items), note = table.concat(names, ", "), icon = Q.MEDIA .. "p_portal", areas = { [d.area] = true }, points = d.points,
      word = L["Lead me there"], go = function() Q.Hub.LeadTo(d.area, areaName(d.area)) end, page = function() Q.Hub.Show("dungeons", { area = d.area }) end }
  end
  local left, all = 0, 0
  for _, e in ipairs(GG.EnchantGoals(GG.Role())) do all = all + 1; if not e.done then left = left + 1 end end
  if all > 0 then out[#out + 1] = { title = L["Best enchants"], sub = L("%d of %d", all - left, all), icon = ICONS .. "Trade_Engraving", done = left == 0, areas = {}, word = L["Open"], go = function() Q.Hub.Show("gear") end } end
  out.loading = loading
  return out
end
function ROWS.reals()
  local out = {}
  local left = FM.LeftToday()
  local on = Q.char.farm and Q.char.farm.kind == "reals"
  out[1] = { title = L["Pix Xizzix in Booty Bay"], sub = L("%d Reals so far, %d left today: rings, cloaks, belts, trinkets", FM.Have(), left), icon = ICONS .. "INV_Misc_Coin_16", areas = {}, word = on and L["Stop"] or L["Lead me"],
    go = function() if on then FM.Stop() else FM.Reals() end end, page = function() FM.Show("reals") end }
  local l = {}
  for _, d in ipairs(FM.DUNGEONS) do local n, all = FM.Left(d); if n > 0 then l[#l + 1] = { d, n, all } end end
  table.sort(l, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1].key < b[1].key end)
  for i = 1, #l do
    local d = l[i][1]
    out[#out + 1] = { title = FM.Title(d), sub = L("%d of %d left today", l[i][2], l[i][3]), icon = Q.MEDIA .. "p_portal", areas = { [d.area] = true }, reals = l[i][2], word = L["Lead me there"], go = function() Q.Hub.LeadTo(d.area, FM.Title(d)) end,
      page = function() Q.Hub.Show("dungeons", { area = d.area }) end, more = i > 3 }
  end
  return out
end
function ROWS.rep()
  local out, seen = {}, {}
  local function add(fac, sub)
    if seen[fac] or #out >= 4 then return end
    local go = FM.ToGo(fac, EXALTED)
    if go <= 0 then return end
    seen[fac] = true
    local st = FM.Standing(fac)
    local on = Q.char.farm and Q.char.farm.kind == "rep" and Q.char.farm.fac == fac
    out[#out + 1] = { title = FM.FacName(fac), sub = L[Q.Gear.STANDING[st or 3]] .. ", " .. sub, icon = ICONS .. "INV_Misc_Ribbon_01", areas = fac == DAWN and { [2057] = true, [2017] = true } or {}, fac = fac,
      word = on and L["Stop"] or L["Farm rep"], go = function() if on then FM.Stop() else FM.Rep(fac, EXALTED) end end, page = function() Q.Hub.St("rep").fac = fac; Q.Hub.Show("rep") end }
  end
  if EG.Has("set2") and FM.ToGo(DAWN, HONORED) > 0 then add(DAWN, L["For Dungeon Set 2"]) end
  if Q.Gear.SpecPicked() then
    for _, b in ipairs(FM.RepList()) do if b.top > 0 and FM.Yours(b.fac) then add(b.fac, L["gear for your spec"]) end end
  end
  add(DAWN, L["The Plaguelands and their dungeons"])
  return out
end
function ROWS.gold()
  local out = {}
  for _, s in ipairs(GG.STEPS) do
    if s.key == "weekly" then
      local st, id = GG.StepState(s)
      out[1] = { title = L[s.title], sub = L["A satchel with 10 to 100 gold"], icon = ICONS .. "INV_Misc_Bag_10", done = st == "done", areas = {}, trip = true, word = L["Lead me"], go = function() GG.GoStep({ step = s, state = st, quest = id }) end }
    end
  end
  for _, p in ipairs(Q.ProfGuide.Mine()) do
    if p[2] < 300 and #out < 4 then
      out[#out + 1] = { title = L[Q.ProfGuide.NAME[p[1]]], sub = L("From %d to 300", p[2]), icon = ICONS .. (Q.Hub.PROF_ICON[p[1]] or "Trade_BlackSmithing"), areas = {}, prof = true, word = L["Open"], go = function() Q.ProfGuide.Show(p[1]) end }
    end
  end
  out[#out + 1] = { title = L["The best ways to make gold now"], sub = L["Economics"], icon = ICONS .. "INV_Misc_Coin_02", areas = {}, word = L["Open"], go = function() Q.Hub.St("eco").tab = nil; Q.Hub.Show("eco") end }
  return out
end
function ROWS.raids()
  local out, got = {}, {}
  for _, r in ipairs(Q.Complete.Raids()) do got[r.name] = r end
  for _, e in ipairs(Q.Attune.LIST) do
    if e.raid and e.open ~= false then
      local a = Q.Attune.Get(e)
      local name = Q.Hub.PlaceOf(e)
      local r = got[name] or got[e.name]
      -- (the Barrow Deeps' brooch only opens its deepest part)
      local need = not a.all and not e.free and e.per == "you"
      out[#out + 1] = { title = name, sub = L("%d players", e.size) .. ", " .. (need and L("Needs: %s", Q.Hub.WhatOf(e)) or L["open to you at level 60"]), icon = e.icon, item = e.icon, face = not e.icon and ICONS .. "INV_Misc_Head_Dragon_01" or nil,
        done = r and r.total > 0 and r.done >= r.total or false, part = r and L("%d of %d", r.done, r.total) or nil, areas = {}, raid = true, open = not need and level() >= 60, zone = e.zone,
        word = (need or level() < 60) and L["More info"] or L["Lead me there"], go = (need or level() < 60) and function() Q.Hub.Show("attune", e.key) end or function() Q.Hub.LeadTo(e.zone, name) end, page = function() Q.Hub.Show("attune", e.key) end }
    end
  end
  return out
end
function ROWS.all()
  local out = {}
  local c = Q.Complete.Get()
  out.loading = not c or nil
  local function part(key, title, icon, go, trip)
    local r = c and c[key]
    if r and r.total and r.total > 0 then out[#out + 1] = { title = L[title], sub = L("%d of %d", r.done, r.total), icon = icon, done = r.done >= r.total, areas = {}, trip = trip, word = L["Open"], go = go } end
  end
  local function comp(key) return function() Q.Hub.Show("all", key) end end
  part("quests", "Quests", "Interface\\GossipFrame\\AvailableQuestIcon", comp("quests"))
  part("dungeons", "Dungeons and raids", Q.MEDIA .. "p_portal", comp("dungeons"))
  part("secrets", "Secrets", ICONS .. "INV_Misc_Book_11", function() Q.Hub.Show("secrets") end)
  part("books", "Library books", ICONS .. "INV_Misc_Book_09", comp("books"))
  if #out == 0 then out[1] = { title = L["What's left"], sub = L["Counting..."], icon = ICONS .. "INV_Crown_01", areas = {}, word = L["Open"], go = function() Q.Hub.Show("all") end } end
  return out
end
-- one goal's rows. A guide that breaks takes only its own goal with it
function EG.Rows(key)
  return kept("rows" .. key, function()
    if not ROWS[key] then return {} end
    local ok, r = pcall(ROWS[key])
    if not ok then if geterrorhandler then geterrorhandler()(r) end return {} end
    return r
  end)
end

-- ------------------------------------------------------------------ today
-- what one evening can do, the best match for your goals first: { key, title, icon, area, goals = { [goal] = why }, n, first, go, word, page }
local WHY = { keys = "keys", set2 = "Dungeon Set 2", gear = "gear for you", reals = "Reals", rep = "reputation", all = "quests" }
local function raidZone(a) for _, e in ipairs(Q.Attune.LIST) do if e.raid and e.zone == a then return true end end return false end
function EG.Today()
  return kept("today", function()
    local by, out = {}, {}
    local function dungeon(area)
      local e = by[area]
      if not e then
        e = { key = "d" .. area, area = area, title = areaName(area), icon = Q.MEDIA .. "p_portal", goals = {}, points = 0, reals = 0 }
        by[area] = e; out[#out + 1] = e
      end
      return e
    end
    local function trip(goal, r, title, why) if r then out[#out + 1] = { key = goal .. r.title, title = title or r.title, icon = r.icon, item = r.item, flat = r.flat, goals = { [goal] = why or r.sub }, points = 0, reals = 0, go = r.go, word = r.word, page = r.page } end end
    for _, goal in ipairs(EG.List()) do
      local first = true
      local rows = EG.Rows(goal)
      if rows.loading then out.loading = true end
      for _, r in ipairs(rows) do
        -- (a raid is nothing for an evening before 60)
        if not r.done and not (r.raid and goal == "raids" and not r.open) then
          local inside = false
          -- (a raid: one place, whatever goals it serves; of the raids alone the first one is enough)
          if goal == "raids" and r.zone and (by[r.zone] or first) then
            local e = dungeon(r.zone)
            e.goals.raids = e.goals.raids or r.sub; e.title, e.page = r.title, r.page; first, inside = false, true
          end
          for a in pairs(goal ~= "raids" and r.areas or {}) do
            inside = true
            local e = not (level() < 60 and raidZone(a)) and dungeon(a) or { goals = {}, points = 0, reals = 0 }
            if goal == "keys" then e.goals.keys = e.goals.keys and e.goals.keys .. ", " .. r.sub or r.sub
            elseif goal == "gear" then e.goals.gear = r.sub; e.points = max(e.points, r.points or 0)
            elseif goal == "reals" then e.reals = e.reals + (r.reals or 0); e.goals.reals = L("%d Reals", e.reals)
            elseif goal == "rep" then e.goals.rep = r.title
            else e.goals[goal] = L["Dungeon Set 2"] end
          end
          -- (what isn't in a dungeon: the first thing of each goal you can do)
          if first and not inside and r.go and goal ~= "gear" and goal ~= "reals" and not (goal == "raids" and not r.open) and not (goal == "all" and #EG.List() > 1) then
            first = false
            trip(goal, r, r.quest and r.note, r.quest and r.note and L[EG.BY[goal].title] or nil)
          end
        end
      end
    end
    -- (finishing everything: the dungeons with quests you haven't done)
    if EG.Has("all") or next(by) then
      for _, d in ipairs(Q.Dungeons:List()) do
        if not d.raid and (d.hi or 60) >= EG.LEAST then
          local n = 0
          for _, id in ipairs(d.quests or {}) do if not QS.done[id] then n = n + 1 end end
          local a = d.area
          if n > 0 and by[a] then by[a].quests = n end
          if n > 0 and EG.Has("all") then local e = dungeon(a); e.quests = n; e.goals.all = n == 1 and L["1 quest"] or L("%d quests", n) end
        end
      end
    end
    for _, e in ipairs(out) do
      e.n, e.first = 0, 99
      for i, k in ipairs(EG.List()) do if e.goals[k] then e.n = e.n + 1; e.first = min(e.first, i) end end
      if e.area then
        local a, name = e.area, e.title
        -- (its quests on the route first when there are any; else just the way there. Inside, the run guide takes over)
        if e.quests then e.word, e.go = L["Do this"], function() P:DungeonMode(a) end else e.word, e.go = L["Lead me there"], function() Q.Hub.LeadTo(a, name) end end
        e.page = e.page or function() Q.Hub.Show("dungeons", { area = a }) end
      end
    end
    table.sort(out, function(a, b)
      if a.n ~= b.n then return a.n > b.n end
      if a.first ~= b.first then return a.first < b.first end
      if a.points ~= b.points then return a.points > b.points end
      if a.reals ~= b.reals then return a.reals > b.reals end
      return a.key < b.key
    end)
    return out
  end)
end
-- why it stands there, in one line, your goals in your order
function EG.Why(e)
  local t = {}
  for _, k in ipairs(EG.List()) do if e.goals[k] then t[#t + 1] = e.goals[k] end end
  return table.concat(t, "  -  ")
end
-- the line in the menu "What would you like to do today?"
function EG.Line()
  if not EG.On() then return L["Attunements, Dungeon Set 2, gear, raids: pick what you want"] end
  local e = EG.Today()[1]
  return e and L("Best today: %s", e.title) or L["Pick what you want to work on"]
end

-- ------------------------------------------------------------------ a new piece without an enchant (setting enchHint, asked once)
-- the best one for it by name, once for each piece
local told = {}
function EG.Enchant(inv)
  if level() < 60 or not Q.Gear.SpecPicked() then return end
  for _, e in ipairs(GG.EnchantGoals(GG.Role())) do
    if e.inv == inv and not e.none and not e.done and not e.other and e.list[1] then return e.list[1] end
  end
end
function EG.TellEnchant(inv)
  local link = GetInventoryItemLink and GetInventoryItemLink("player", inv)
  if type(link) ~= "string" or Q.Secret(link) or told[link] then return end
  local x = EG.Enchant(inv)
  if not x then return end
  told[link] = true
  Q:Print(L("%s has no enchant yet. The best for you: %s. %s", link, Q.Color(Q.T.HEX.gold, GG.EnchantName(x)), GG.EnchantWhere(x)))
end
