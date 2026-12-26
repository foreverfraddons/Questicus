-- The big window's pages, second half: Farming (Reals, reputation, mobs), Professions, Reputation, Secrets, Options. What they
-- show comes from Farm.lua, Grind.lua, ProfGuide.lua, Secrets.lua and Options.lua.
local Q = Questicus
local L = Q.L
local T = Q.T
local D = Q.Data
local HB = Q.Hub
local GG = Q.GearGuide
local FM = Q.Farm
local GR = Q.Grind
local PG = Q.ProfGuide
local K = T.Kit
local floor, max, min, ceil = math.floor, math.max, math.min, math.ceil
local ICONS = "Interface\\Icons\\"
local GREEN = { 0.25, 1, 0.35 }

-- ------------------------------------------------------------------ Farming: Reals
local function dungeonPic(d)
  local e = Q.Dungeons.EntryOf(d.area)
  if e then return HB.DungeonPic(e) end
  local dn = D:Dungeon(d.area)
  return (Q.Dungeons.Art(dn and dn[1] or d.title))
end
local function realsPage(c, w, y, st)
  local have = FM.Have()
  local left, all = FM.LeftToday()
  local f = Q.char.farm
  f = f and f.kind == "reals" and f or nil
  GG.Hold(true)
  local list = FM.Mine(function(id) return FM.COST[id] ~= nil end)
  -- choosing what to buy
  if st.pick then
    c:Text(0, y, w - 200, L["What to buy, for your spec"], 13, "accent")
    c:Button(w, y - 5, 0, 24, L["Back"], function() st.pick = nil; HB.Refresh() end, { right = true })
    y = y + 28
    local cw = floor((w - 8) / 2)
    if #list == 0 then c:Text(0, y, w, Q.Gear.SpecPicked() and L["Nothing for your spec."] or L["Pick your spec in the gear guide first (/qc bis)."], 12, "dim") end
    for i, e in ipairs(list) do
      local x, yy = ((i - 1) % 2) * (cw + 8), y + floor((i - 1) / 2) * 52
      local nm, icon, q, there = K.ItemLook(e.id)
      if not there then HB.loading = true end
      c:Card(x, yy, cw, 46, { item = e.id, sel = f and f.item == e.id, fn = function() st.pick, st.item = nil, e.id; FM.Reals(e.id); HB.Refresh() end, tip = { L["Click: farm it"] } })
      c:Icon(x + 10, yy + 7, 32, icon, q)
      c:Text(x + 52, yy + 8, cw - 112, nm, 13, q)
      c:Text(x + 52, yy + 26, cw - 62, L("%d Reals", FM.COST[e.id]) .. " - " .. (e.worn and L["done"] or FM.DaysText(FM.COST[e.id] - have)), 12, "dim")
      c:Text(x + cw - 10, yy + 8, 54, e.worn and L["done"] or e.gain > 0 and Q.Gear.Num(e.gain, true) or "", 12, GREEN, { right = true })
    end
    y = y + ceil(#list / 2) * 52 + 6
    c:Button(0, y, 0, 24, L["Just the Reals"], function() st.pick, st.item = nil, nil; FM.Reals(); HB.Refresh() end, { tip = L["No item in mind yet: every boss that's left today"] })
    GG.Hold(false)
    return y + 34
  end
  -- the item it's for
  local item = f and f.item or not f and st.item or nil
  if not f and not item then for _, e in ipairs(list) do if not e.worn and e.gain > 0 then item = e.id; break end end end
  GG.Hold(false)
  local cost = item and FM.COST[item]
  c:Card(0, y, w, 74, { item = item })
  local nm, icon, q = (K.ItemLook(FM.REAL)), ICONS .. "INV_Misc_Coin_16", T.c.gold
  if item then nm, icon, q = K.ItemLook(item) end
  c:Icon(14, y + 13, 46, icon, q)
  c:Text(74, y + 12, w - 380, nm, 14, q)
  c:Text(w - 226, y + 12, 160, cost and L("%d of %d Reals", have, cost) or L("You have %d", have), 14, "text", { right = true })
  c:Bar(74, y + 34, w - 300, cost and have / cost or min(1, have / 250), 8)
  c:Text(74, y + 49, 260, D:Name("c" .. FM.TRADER) .. ", " .. L["Booty Bay"], 12, "dim")
  if cost then c:Text(w - 226, y + 49, 330, have >= cost and L["you have enough"] or L("%d to go, %s", cost - have, FM.DaysText(cost - have)), 12, "good", { right = true }) end
  c:Button(w - 14, y + 11, 196, 24, f and L["Stop farming"] or have >= (cost or 1e9) and L["Lead me to him"] or L["Farm it: make it my route"], function()
    if f then FM.Stop() elseif have >= (cost or 1e9) then
      local p = D:Points("c" .. FM.TRADER)[1]
      if p then GG.WayTo(p, D:Name("c" .. FM.TRADER)) else GG.WayMap(1434, 0.284, 0.758, D:Name("c" .. FM.TRADER)) end
    else FM.Reals(item) end
    HB.Soon()
  end, { right = true, sel = f ~= nil })
  c:Button(w - 14, y + 40, 196, 22, item and L["Other item"] or L["Pick an item"], function() st.pick = true; HB.Refresh() end, { right = true })
  y = y + 84
  -- the dungeons: the one you picked with its bosses, the others beside it
  local done = FM.Today().done
  local cur
  for _, d in ipairs(FM.DUNGEONS) do if d.key == st.dg then cur = d end end
  if not cur then for _, d in ipairs(FM.DUNGEONS) do if (FM.Left(d)) > 0 and (not cur or FM.Left(d) > FM.Left(cur)) then cur = d end end end
  cur = cur or FM.DUNGEONS[1]
  local lw = floor(w * 0.5)
  local rows = ceil(#cur.bosses / 2)
  c:Card(0, y, lw, 74 + rows * 25 + 10)
  c:Icon(13, y + 12, 46, dungeonPic(cur), true)
  c:Text(72, y + 14, lw - 170, FM.Title(cur), 14, "gold")
  local open = 0
  for _, npc in ipairs(cur.bosses) do if not done[npc] then open = open + 1 end end
  c:Text(72, y + 35, lw - 170, L("%d of %d bosses left", open, #cur.bosses), 12, "dim")
  c:Button(lw - 12, y + 22, 0, 24, L["Lead me"], function() HB.LeadTo(cur.area, FM.Title(cur)) end, { right = true })
  c:Rect(1, y + 68, lw - 2, 1, "line")
  local bw = floor((lw - 16) / 2)
  for i, npc in ipairs(cur.bosses) do
    local x, yy = 8 + ((i - 1) % 2) * bw, y + 74 + floor((i - 1) / 2) * 25
    local n = FM.Gives(cur, npc)
    c:Card(x, yy, bw - 2, 24, { flat = true, fn = function() FM.SetDone(npc, not done[npc]); HB.Refresh() end, tip = { FM.BossName(npc),
      n == 0 and L["Nobody has reported a Real from this one yet."] or L("Reals a day: %d", n), L["Ticked off when he dies. Click to tick it yourself."] } })
    c:Tick(x + 7, yy + 5, done[npc])
    c:Text(x + 28, yy + 5, bw - 60, FM.BossName(npc), 12, done[npc] and "dim" or "text")
    if n ~= 1 then c:Text(x + bw - 8, yy + 5, 24, n == 0 and "?" or "x" .. n, 12, "accent", { right = true }) end
  end
  local yl = y + 74 + rows * 25 + 18
  local rx, rw, yy = lw + 12, w - lw - 12, y
  for _, d in ipairs(FM.DUNGEONS) do
    if d ~= cur then
      local l, a = FM.Left(d)
      c:Card(rx, yy, rw, 36, { fn = function() st.dg = d.key; HB.Refresh() end, right = function() HB.LeadTo(d.area, FM.Title(d)) end, tip = { FM.Title(d), L["Click: its bosses. Right-click: lead me there."] } })
      c:Icon(rx + 6, yy + 5, 26, dungeonPic(d), true)
      c:Text(rx + 42, yy + 11, rw - 140, FM.Title(d), 12, l > 0 and "text" or "dim")
      c:Text(rx + rw - 10, yy + 11, 96, a == 0 and "?" or l == 0 and L["done for today"] or L("%d Reals", l), 12, l > 0 and "accent" or a == 0 and "dim" or "good", { right = true })
      yy = yy + 40
    end
  end
  y = max(yl, yy + 4)
  local back = max(60, FM.Today().reset - ((GetServerTime and GetServerTime()) or (time and time()) or 0))
  c:Text(0, y, w, L("%d Reals left today, %d on a full day. Bosses are ticked off when they die and are back in %s.", left, all, FM.Clock(back)), 12, "dim")
  return y + 22
end

-- ------------------------------------------------------------------ Reputation
local WAY_ICON = { bg = ICONS .. "INV_BannerPVP_01", quests = "Interface\\GossipFrame\\AvailableQuestIcon", mobs = ICONS .. "INV_Sword_04", again = ICONS .. "INV_Misc_Note_01" }
local STANDS = { 4, 5, 6, 7 }
-- (c: what you picked, s: the list beside it)
local function repPage(c, w, y, st, s0, lw)
  GG.Hold(true)
  -- (asked for by name: it stays picked, gear or not)
  if FM.showFac then st.fac, FM.showFac = FM.showFac, nil end
  local gear, all = FM.RepList(), FM.All()
  local f = Q.char.farm
  f = f and f.kind == "rep" and f or nil
  -- the list: the ones with gear for you, then all of them by kind
  local list, by = {}, {}
  if #gear > 0 then
    list[1] = { head = L["Gear for your spec"] }
    for _, b in ipairs(gear) do by[b.fac] = b; list[#list + 1] = b end
  end
  local group
  for _, a in ipairs(all) do
    if not by[a.fac] then
      if a.group ~= group then group = a.group; list[#list + 1] = { head = L[FM.GROUPS[group]] } end
      by[a.fac] = { fac = a.fac, items = {}, top = 0, need = 7 }
      list[#list + 1] = by[a.fac]
    end
  end
  local want = st.fac or f and f.fac
  if want and not by[want] then by[want] = { fac = want, items = {}, top = 0, need = 7 }; table.insert(list, 1, by[want]) end
  local cur = by[want]
  FM.found = list
  for _, b in ipairs(list) do if not cur and b.fac then cur = b end end
  local yy = 0
  if not Q.Gear.SpecPicked() then
    s0:Card(0, yy, lw, 48, { fn = function() HB.Show("gear") end, line = "accent" })
    s0:Text(12, yy + 8, lw - 24, L["Pick your spec: the reputations with gear for it come first here"], 12, "accent", { wrap = true, lines = 2 })
    yy = yy + 56
  end
  for _, b in ipairs(list) do
    if b.head then
      s0:Text(2, yy + 4, lw, b.head, 12, "accent"); yy = yy + 24
    else
      local s, v = FM.Standing(b.fac)
      local on = f and f.fac == b.fac
      local items = #b.items > 0
      if b == cur then st.at = yy end
      s0:Card(0, yy, lw, items and 48 or 40, { sel = b == cur, fn = function() st.fac = b.fac; HB.canvasTop(); HB.Refresh() end, tip = { FM.FacName(b.fac), on and L["You're farming it now."] or false } })
      s0:Text(12, yy + 6, lw - 106, FM.FacName(b.fac), 13, on and "good" or b == cur and "gold" or "text")
      s0:Text(lw - 10, yy + 7, 90, L[Q.Gear.STANDING[s or 3]], 12, s == 7 and "good" or "accent", { right = true })
      s0:Bar(12, yy + 26, lw - (items and 100 or 24), max(0, v or 0) / FM.NEED[7])
      if items then s0:Text(lw - 10, yy + 25, 78, HB.Items(#b.items), 12, "dim", { right = true }) end
      yy = yy + (items and 52 or 44)
    end
  end
  if not cur then GG.Hold(false); return 1, yy end
  -- the one you picked: how far you are, what to go for, go
  local dx, dw, ry = 0, w, y
  local src = FM.Sources(cur.fac)
  local s, v = FM.Standing(cur.fac)
  local on = f and f.fac == cur.fac
  local goal = on and f.stand or st.goal and st.goal[cur.fac] or cur.need >= 4 and cur.need or 7
  if (s or 3) >= goal then goal = on and goal or 7 end
  local top = (s or 3) >= 7
  local best = FM.BestWay(cur.fac, src)
  c:Card(dx, ry, dw, top and 58 or 92)
  c:Text(dx + 14, ry + 11, dw - 170, FM.FacName(cur.fac), 16, "gold")
  c:Text(dx + 14, ry + 34, dw - 170, L("You: %s, %s points", L[Q.Gear.STANDING[s or 3]], FM.Num(v or 0)), 12, "dim")
  if not top then
    if on or best then
      c:Button(dx + dw - 12, ry + 14, 0, 28, on and L["Stop"] or L["Farm it"], function()
        if on then FM.Stop() else FM.Rep(cur.fac, goal, nil) end
        HB.Soon()
      end, { right = true, sel = on })
    end
    c:Text(dx + 14, ry + 65, 80, L["Go for"], 12, "dim")
    local bx = dx + 14 + 80
    for _, g in ipairs(STANDS) do
      if g > (s or 3) then
        bx = bx + c:Button(bx, ry + 60, 0, 22, L[Q.Gear.STANDING[g]], function()
          st.goal = st.goal or {}; st.goal[cur.fac] = g
          if on then FM.Rep(cur.fac, g, f.item, f.way) end
          HB.Soon()
        end, { sel = g == goal, tip = { L[Q.Gear.STANDING[g]], L("%s to go", FM.Num((FM.ToGo(cur.fac, g)))) } }) + 5
      end
    end
  end
  ry = ry + (top and 66 or 100)
  for _, x in ipairs(cur.items) do
    local mine = f and f.item == x.e.id
    local go = FM.ToGo(cur.fac, x.stand)
    local nm, icon, q, there = K.ItemLook(x.e.id)
    if not there then HB.loading = true end
    c:Card(dx, ry, dw, 46, { item = x.e.id, sel = mine, fn = function() if mine then FM.Stop() else HB.Go(x.e.id) end HB.Soon() end, tip = { GG.Where(x.e.id) or false } })
    c:Icon(dx + 10, ry + 7, 32, icon, q)
    local r = dx + dw - 8
    if not x.e.worn then r = r - c:Button(r, ry + 11, 0, 24, mine and L["Stop"] or go > 0 and L["Farm rep"] or L["Lead me"], function()
      if mine then FM.Stop() elseif go > 0 then FM.Rep(cur.fac, x.stand, x.e.id) else HB.Go(x.e.id) end
      HB.Soon()
    end, { right = true, sel = mine }) - 8 end
    c:Text(r, ry + 16, 90, x.e.worn and L["you wear it"] or x.e.gain > 0 and Q.Gear.Num(x.e.gain, true) or "", 12, GREEN, { right = true })
    c:Text(dx + 52, ry + 8, r - dx - 150, nm, 13, q)
    c:Text(dx + 52, ry + 26, r - dx - 150, L[Q.Gear.STANDING[x.stand]] .. " - " .. (go > 0 and L("%s to go", FM.Num(go)) or L["you have it"]), 12, "dim")
    ry = ry + 52
  end
  GG.Hold(false)
  -- how to raise it
  if not top then
    c:Text(dx, ry + 6, dw, L["Ways to raise it"], 13, "accent"); ry = ry + 28
    local n = 0
    for _, k in ipairs(FM.Ways(cur.fac, src)) do
      n = n + 1
      local this = on and f.way == k.key
      c:Card(dx, ry, dw, 42, { sel = this, tip = { L[k.name], k.sub } })
      c:Icon(dx + 12, ry + 9, 24, WAY_ICON[k.key], k.key ~= "quests" and true or nil)
      c:Text(dx + 48, ry + 6, dw - 150, L[k.name], 12, "text")
      c:Text(dx + 48, ry + 23, dw - 150, k.sub, 12, "dim")
      if not k.later then
        c:Button(dx + dw - 8, ry + 9, 0, 24, this and L["Stop"] or L["Do this"], function()
          if this then FM.Stop() else FM.Rep(cur.fac, goal, on and f.item or nil, k.key) end
          HB.Soon()
        end, { right = true, sel = this })
      end
      ry = ry + 48
      if k.key == "mobs" then
        local low = FM.Lowers(cur.fac, src)
        if #low > 0 then
          local _, h = c:Text(dx + 12, ry - 2, dw - 24, L("Careful: killing them lowers %s.", table.concat(low, ", ")), 12, { 1, 0.62, 0.25 }, { wrap = true })
          ry = ry + h + 8
        end
      end
    end
    if n == 0 then c:Text(dx, ry, dw, L["Questicus doesn't know a way yet."], 12, "dim"); ry = ry + 20 end
  end
  -- what it sells
  local goods, any = FM.Rewards(cur.fac), false
  for g = 3, 7 do
    local l = goods[g]
    if l then
      if not any then
        any = true
        c:Text(dx, ry + 6, dw - 150, L["What it sells"], 13, "accent")
        local npc, spots = FM.Quarter(cur.fac)
        if npc then
          c:Button(dx + dw, ry + 2, 0, 22, L["Lead me there"], function()
            local bp = Q.Planner.NearestPoint(spots)
            if bp then GG.WayTo(bp, D:Name("c" .. npc)) end
          end, { right = true, tip = { D:Name("c" .. npc) } })
        end
        ry = ry + 32
      end
      local per = max(1, floor((dw - 100) / 32))
      local shown = min(#l, per * 2)
      if shown < #l then shown = shown - 1 end
      local rows = ceil(#l > shown and 2 or shown / per)
      c:Card(dx, ry, dw, rows * 32 + 8)
      c:Text(dx + 10, ry + 13, 80, L[Q.Gear.STANDING[g]], 12, (s or 3) >= g and "good" or "dim")
      for i = 1, shown do
        local id = l[i]
        local _, icon, q, there = K.ItemLook(id)
        if not there then HB.loading = true end
        local ix, iy = dx + 94 + ((i - 1) % per) * 32, ry + 6 + floor((i - 1) / per) * 32
        c:Card(ix - 1, iy - 1, 30, 30, { flat = true, item = id })
        c:Icon(ix, iy, 27, icon, q)
      end
      if shown < #l then c:Text(dx + 94 + ((shown) % per) * 32 + 14, ry + 13 + 32, 30, "+" .. (#l - shown), 12, "dim", { center = true }) end
      ry = ry + rows * 32 + 14
    end
  end
  return ry, yy
end

-- ------------------------------------------------------------------ Farming: mobs (grind mode)
local function mobsPage(c, w, y)
  local set0, g = GR.Set(), GR.On()
  local loot = set0.goal == "loot" or (Q.player.level or 1) >= 60
  GR.Fresh()
  local x = 0
  if (Q.player.level or 1) < 60 then x = x + c:Button(x, y, 0, 24, loot and L["Goal: loot"] or L["Goal: XP"], function() set0.goal = loot and "xp" or "loot"; GR.Search(); HB.Refresh() end,
    { tip = L["XP: the most XP an hour. Loot: the most coin an hour - gold, what vendors pay for the drops, skins if you skin."] }) + 6 end
  local NEXT = { avoid = "few", few = "any", any = "avoid" }
  local WORD = { avoid = L["Casters: avoid"], few = L["Casters: a few"], any = L["Casters: any"] }
  x = x + c:Button(x, y, 0, 24, WORD[set0.casters] or WORD.avoid, function() set0.casters = NEXT[set0.casters] or "few"; GR.Search(); HB.Refresh() end,
    { tip = L["How many casters a place may have: avoid them, a few, or don't care."] }) + 6
  if g then c:Button(x, y, 0, 24, L["Stop grinding"], function() GR.Stop(); HB.Refresh() end, { sel = true }) end
  y = y + 32
  local note
  local list = GR.list or {}
  if GR.finding then note = L["Looking for the best places..."]
  elseif #list == 0 then note = L["No good place found for your level with these settings."]
  elseif g then note = L("Grinding: %s", GR.MobNames(g)) .. (GR.Rate() and ("  -  " .. GR.Rate()) or "")
  else note = L["Mobs of your level, packed close together, best place first. Click one and the arrow leads you round it."] end
  local _, h = c:Text(0, y, w, note, 12, "dim", { wrap = true })
  y = y + h + 10
  for i, s in ipairs(list) do
    local on = GR.Same(g, s)
    local names = {}
    for k = 1, min(3, #s.mobs) do names[k] = D:Name("c" .. s.mobs[k][1]) end
    c:Card(0, y, w, 46, { sel = on, fn = function() if on then GR.Stop() else GR.Start(s) end HB.Soon() end, tip = function()
      local t = { GR.ZoneOf(s), L("About %d mobs at %d stops, a loop of %d yards", s.n, #s.stops, floor(s.len + 0.5)) }
      if s.danger > 0 then t[#t + 1] = L("Careful: %d elites, much higher mobs or enemy guards close by", s.danger) end
      t[#t + 1] = on and L["You're grinding here - click to stop"] or L["Click: grind here"]
      return t
    end })
    c:Text(12, y + 15, 20, tostring(i), 12, "dim")
    c:Text(36, y + 8, w - 200, table.concat(names, ", "), 13, "gold")
    c:Text(36, y + 26, w - 200, GR.ZoneOf(s) .. "  -  " .. (s.lo == s.hi and L("Level %s", s.lo) or L("Level %d-%d", s.lo, s.hi)) .. "  -  " .. L("%d%% casters", floor(s.casters * 100 + 0.5)) .. "  -  "
      .. (s.go >= 1200 and L["far away"] or L("%d min away", max(1, floor(s.go / 60 + 0.5)))), 12, "dim")
    c:Text(w - 14, y + 14, 150, loot and L("%s/h", GR.Coin(s.cph)) or L("%s XP/h", GR.Num(s.xph)), 14, "accent", { right = true })
    y = y + 52
  end
  return y
end
local function clearFarm(st, t) return function() st.tab, st.pick = t, nil; HB.canvasTop(); HB.Refresh() end end
HB.Page({ key = "farm", title = "Farming", icon = Q.MEDIA .. "p_farm", enter = function(which)
  if which == "rep" then which = nil end
  if which then HB.St("farm").tab = which end
end, draw = function(c, w)
  local st = HB.St("farm")
  local lv = Q.player.level or 1
  local tab = st.tab or lv >= 55 and "reals" or "mobs"
  local tabs = {}
  if lv >= 55 then tabs[1] = { L["Reals"], clearFarm(st, "reals"), tab == "reals" } end
  tabs[#tabs + 1] = { L["Reputation"], function() HB.Show("rep") end }
  tabs[#tabs + 1] = { L["Mobs"], clearFarm(st, "mobs"), tab == "mobs" }
  c:Tabs(w, 0, tabs)
  c:Text(0, 2, 300, L["Farming"], 18, "accent")
  if tab == "reals" and lv >= 55 then return realsPage(c, w, 38, st) end
  return mobsPage(c, w, 38)
end })

-- ------------------------------------------------------------------ Professions
local PROF_ICON = { [164] = "Trade_BlackSmithing", [165] = "INV_Misc_ArmorKit_17", [171] = "Trade_Alchemy", [182] = "Spell_Nature_NatureTouchGrow", [185] = "INV_Misc_Food_15",
  [186] = "Trade_Mining", [197] = "Trade_Tailoring", [202] = "Trade_Engineering", [333] = "Trade_Engraving", [393] = "INV_Misc_Pelt_Wolf_01", [356] = "Trade_Fishing", [129] = "Spell_Holy_SealOfSacrifice" }
-- a button of the buying trip (BuyTrip.lua), as Kit draws it
local function tripLook(b) return { tip = b[3], sel = b.kind == "strong", good = b.kind == "on", dim = b.kind == "off" } end
-- buttons one after the other, a new line where one doesn't fit any more; returns where the last line starts, and its free x
local function flow(c, x, y, w, list)
  local bx = x
  for _, b in ipairs(list) do
    local bw = c:Button(0, -200, 0, 20, b[1], nil)
    if bx > x and bx + bw > x + w then bx, y = x, y + 24 end
    c:Button(bx, y, min(bw, w), 20, b[1], b[2], b.look)
    bx = bx + min(bw, w) + 6
  end
  return y, bx
end
local function matLine(c, x, y, w, m, line0, key, o)
  local item, need = m[1], m[2]
  local have = PG.Have(item)
  local miss = max(0, need - have)
  local nm, icon, q, there = K.ItemLook(item)
  if not there then HB.loading = true end
  -- (one you make yourself - a bolt, a bar: its button first, buying and farming the rest under it)
  local make = miss > 0 and PG.MatCraft(line0, item, miss, o.have) or nil
  if make and make.kind == "short" then make = nil end
  local h = miss > 0 and (make and 82 or 58) or 36
  local card = c:Card(x, y, w, h, { flat = not (o.lit or o.sel), sel = o.lit or o.sel, item = item, fn = o.fn, tip = function() local t = PG.MatTip(m); if o.tip then t[#t + 1] = o.tip end; return t end })
  c:Icon(x + 8, y + 5, 26, icon, q)
  c:Text(x + 44, y + 4, w - 128, nm, 12, "text")
  c:Text(x + w - 8, y + 4, 82, L("%d of %d", min(have, need), need), 12, miss == 0 and "good" or "text", { right = true })
  c:Bar(x + 44, y + 21, w - 52, need > 0 and have / need or 1)
  if miss > 0 then
    local price, how = PG.Price(item)
    c:Text(x + w - 8, y + 34, 80, PG.Coin(price * miss) .. (how == "guess" and "?" or ""), 12, "dim", { right = true })
    local bx, by = x + 8, y + 31
    if make then
      c:Button(bx, by, 0, 20, PG.CraftText(make), function()
        PG.Craft(make, function() local _, mine = PG.Mine(); return PG.MatCraft(line0, item, max(0, need - PG.Have(item)), mine) end)
      end, { sel = make.kind == "craft" or make.kind == "part" or make.kind == "run" or make.kind == "train", dim = make.kind == "busy", tip = PG.CraftTip(make, line0, true) })
      by = by + 24
    end
    -- (the first line leaves room for the price at its end)
    local list, wide = {}, w - 16 - (make and 0 or 62)
    local onList = HB.OnList(item)
    local trip = Q.BuyTrip.Find(item) ~= nil
    -- (on EyeKneed's list already, all you still need: says so; a click shows it there)
    if not trip and onList and onList >= miss then
      c:Icon(bx + 2, by + 3, 14, "Interface\\RaidFrame\\ReadyCheck-Ready")
      bx, wide = bx + 20, wide - 20
      list[1] = { L["On the list"], function() HB.ShowList({ [item] = true }) end, look = { sel = true, tip = L["Click: EyeKneed's shopping list"] } }
    else
      local bs = Q.BuyTrip.Buttons(item, miss, key)
      for i, b in ipairs(bs or {}) do list[i] = { b[1], function() b[2](); HB.Soon() end, look = tripLook(b) } end
      if not bs then list[1] = { L["Auction list"], function() PG.BuyMat(item, miss, key); HB.Soon() end, look = { tip = PG.BuyTip(item) } } end
    end
    if PG.FarmFor(item, miss, line0) then list[#list + 1] = { L["Farm route"], function() PG.FarmMat(item, miss, line0); HB.Soon() end, look = { tip = L["Puts what you still need on EyeKneed's farm list, with a route"] } } end
    local last = flow(c, bx, by, wide, list)
    if last > by then h = h + last - by; card:SetHeight(h) end
  end
  return h + 4
end
-- the button of a step: how it stands now, what a click does
local function stepMake(line0, s, skill, cap, have, mine)
  local make = mine and PG.StepCraft(line0, s, skill, cap, have) or nil
  if not make then return nil end
  return make, function()
    PG.Craft(make, function()
      local list, now = PG.Mine()
      for _, p in ipairs(list) do if p[1] == line0 then return PG.StepCraft(line0, s, p[2], p[3], now) end end
    end)
  end
end
-- the middle of the wheel while no milestone is there: the step you're on, with its button (row: a line of buttons, ProfWheel.lua); returns where it ends
function HB.WheelNow(m, w, y, row, line0, skill, cap, mine, rt, have)
  local function text(t, size, color, lines) local _, h = m:Text(0, y, w, t, size, color, { wrap = true, center = true, lines = lines or 2 }); y = y + h + 3 end
  if skill >= 300 then text("300", 22, "accent"); text(L["You're done with this one."], 12, "good"); return y end
  local s = rt and rt.steps[1]
  if not s then
    text(L("%d of 300", mine and skill or 0), 20, "accent")
    local g = PG.IsGather(line0) and PG.GatherSteps(line0, skill)[1]
    if g and g.nodes then text(L("Now: %s", D:Name("o" .. g.nodes[1].id)), 13, "gold")
    elseif g then text(g.fish and L["Fish wherever you like"] or L("Beasts of level %d-%d", g.low, g.high), 13, "gold") end
    text(L["Point at a milestone to see how to get it"], 11, "dim")
    return y
  end
  m:Icon(floor(w / 2) - 17, y, 34, PG.IconOf(s.r.m), true); y = y + 40
  text(PG.RecipeName(s.spell, s.r), 14, "gold")
  text(L("%d to %d", s.from, s.to) .. "  -  " .. L("about %d", s.crafts), 12, "text", 1)
  local make, click = stepMake(line0, s, skill, cap, have, mine)
  -- (whom you learn it from, or what part of it)
  local learn = PG.LearnText(s)
  if make and learn then text(learn, 12, "accent")
  elseif make and make.of then text(L("needs %s first", PG.RecipeName(make.spell, D.db.recipe[make.spell])), 12, "accent") end
  local bs = make and make.kind == "recipe" and Q.BuyTrip.Buttons(make.item, 1, "recipe", L["Buy the recipe"])
  if bs and #bs > 1 then
    local list = {}
    for k, b in ipairs(bs) do list[k] = { b[1], function() b[2](); HB.Soon() end, b[3] } end
    return row(y + 3, list)
  end
  if make then return row(y + 3, { { PG.CraftText(make), click, PG.CraftTip(make, line0) } }) end
  if learn then text(learn, 12, "accent") end
  return y
end
-- the buying trip, on top of the right column: its stops in order, what each costs, the whole of it and your money; returns its height
local function tripBox(r, rw)
  local BT = Q.BuyTrip
  if not (r and BT.Active() and #BT.stops > 0) then return 0 end
  r:Text(12, 11, rw - 100, L["Buying trip"], 13, "accent")
  r:Button(rw - 8, 7, 0, 20, L["Cancel"], function() BT.Cancel(); HB.Soon() end, { right = true, dim = true, tip = L["Ends the trip: nothing on it is bought"] })
  local y = 34
  for i, s in ipairs(BT.stops) do
    local top, what = y, {}
    for k, e in ipairs(s.items) do what[k] = e.n .. " " .. D:Name("i" .. e.item) end
    local place = BT.Place(s.p)
    r:Text(12, y + 4, 16, tostring(i), 13, s.wait and "dim" or "accent")
    local _, h1 = r:Text(28, y + 4, rw - 106, (s.npc and D:Name("c" .. s.npc) or "?") .. (place and ", " .. place or ""), 12, s.wait and "dim" or "text", { wrap = true })
    r:Text(rw - 12, y + 4, 66, BT.Money(s.cost), 12, s.wait and "dim" or "text", { right = true })
    local _, h2 = r:Text(28, y + 7 + h1, rw - 40, table.concat(what, ", "), 12, "dim", { wrap = true })
    y = y + 7 + h1 + h2 + 5
    if s.wait then local _, h3 = r:Text(28, y - 2, rw - 40, L["Sold out for now"], 12, "accent", { wrap = true }); y = y + h3 + 3 end
    r:Card(4, top, rw - 8, y - top, { flat = true, tip = { s.wait and L["Look there again later, or take it off the trip."] or L["Click: lead me there"] },
      fn = not s.wait and function() BT.Lead(s); HB.Soon() end or nil })
  end
  local all, purse = BT.Total(), BT.Purse()
  local ok = purse >= all
  y = y + 4
  r:Text(12, y, rw - 100, L["Total"], 12, "text"); r:Text(rw - 12, y, 90, BT.Money(all), 12, "gold", { right = true })
  y = y + 18
  local _, h = r:Text(12, y, rw - 100, ok and L["Enough, left after"] or L["Not enough, missing"], 12, ok and "good" or "bad", { wrap = true })
  r:Text(rw - 12, y, 90, BT.Money(math.abs(purse - all)), 12, ok and "good" or "bad", { right = true })
  y = y + h + 10
  r:Card(0, 0, rw, y, { under = true })
  return y + 10
end
HB.Page({ key = "prof", title = "Professions", icon = ICONS .. "Trade_BlackSmithing", split = 190, head = 40,
  right = function() return not PG.IsGather(PG.line) and 236 or nil end, enter = function(line0)
  if type(line0) == "number" then PG.line = line0 end
  Q.ProfWheel.over = nil
  if not PG.line then local mine = PG.Mine(); PG.line = mine[1] and mine[1][1] or 197 end
  PG.Forget()
end, draw = function(c, w, _, s0, lw, top, pw, r0, rw)
  local st = HB.St("prof")
  local mine, have = PG.Mine()
  if not PG.line then PG.line = mine[1] and mine[1][1] or 197 end
  local line0 = PG.line
  local cur
  for _, p in ipairs(mine) do if p[1] == line0 then cur = p end end
  local skill, cap = cur and cur[2] or 1, cur and cur[3] or 75
  local gather = PG.IsGather(line0)
  local tabs = {}
  if not gather then
    local m = PG.Method()
    tabs[1] = { L["Fast"], function() Q.prefs.profMethod = "fast"; HB.Refresh() end, m == "fast", L["The way with the fewest crafts."] }
    tabs[2] = { L["Cheap"], function() Q.prefs.profMethod = "cheap"; HB.Refresh() end, m == "cheap", L["The way that costs the least in materials."] }
  end
  tabs[#tabs + 1] = { L["Everything in one list"], function() PG.Show(line0, true) end, false, L["Tools, ranks, every step's materials - in a window of its own"] }
  local x0 = top:Tabs(pw, 0, tabs)
  top:Text(0, 2, x0 - 10, L("%s to 300", L[PG.NAME[line0]]), 18, "accent")
  -- yours first, then the others
  local yy = 0
  local all = {}
  for _, p in ipairs(mine) do all[#all + 1] = p end
  local rest = {}
  for _, t in ipairs({ PG.CRAFTS, PG.GATHER }) do for _, l in ipairs(t) do if not have[l] then rest[#rest + 1] = { l } end end end
  if st.others or not cur then for _, p in ipairs(rest) do all[#all + 1] = p end end
  for _, p in ipairs(all) do
    s0:Card(0, yy, lw, 44, { sel = p[1] == line0, fn = function()
      PG.line, st.pick, st.mat, st.mark = p[1], nil, nil, nil
      HB.canvasTop(); if HB.Right() then HB.Right().scroll:SetVerticalScroll(0) end
      HB.Refresh()
    end })
    s0:Icon(7, yy + 7, 30, ICONS .. (PROF_ICON[p[1]] or "INV_Misc_Book_09"), true)
    s0:Text(46, yy + 8, lw - 88, L[PG.NAME[p[1]]], 12, p[2] and "text" or "dim")
    s0:Text(lw - 8, yy + 8, 36, p[2] and tostring(p[2]) or "-", 12, "dim", { right = true })
    s0:Bar(46, yy + 27, lw - 56, (p[2] or 0) / 300)
    yy = yy + 48
  end
  if not st.others and cur then s0:Button(0, yy, 0, 22, L["Other professions"], function() st.others = true; HB.Refresh() end); yy = yy + 28 end
  -- the milestones of the wheel, by name
  local marks = Q.ProfWheel.List(line0)
  if #marks > 0 then
    s0:Text(8, yy + 10, lw - 16, L["Milestones"], 13, "accent"); yy = yy + 32
    for _, m in ipairs(marks) do
      s0:Card(0, yy, lw, 26, { flat = st.mark ~= m.key, sel = st.mark == m.key, tip = { m.name, L["Click: how to get it, in the middle of the wheel"] }, fn = function()
        st.mark = st.mark ~= m.key and m.key or nil
        HB.canvasTop(); HB.Refresh()
      end })
      s0:Icon(6, yy + 4, 18, m.icon, K.Qual(m.q), { grey = not m.known and m.skill > skill, alpha = not m.known and m.skill > skill and 0.75 or 1 })
      s0:Text(31, yy + 6, lw - 68, m.short or m.name, 12, m.known and "good" or K.Qual(m.q))
      s0:Text(lw - 8, yy + 6, 34, tostring(m.skill), 12, "dim", { right = true })
      yy = yy + 28
    end
  end
  -- the steps
  local mx, mw = 0, w
  local my = 0
  if not cur then local _, h = c:Text(mx, my, mw, L("You don't have %s yet - this is the way from 1.", L[PG.NAME[line0]]), 12, "dim", { wrap = true }); my = my + h + 8 end
  local rt = not gather and skill < 300 and PG.RouteNow(line0, skill) or nil
  my = my + Q.ProfWheel.Draw(c, mx, my, mw, { line = line0, skill = skill, cap = cap, mine = cur ~= nil, steps = rt and rt.steps, st = st,
    middle = function(m, sw, y, row) return HB.WheelNow(m, sw, y, row, line0, skill, cap, cur ~= nil, rt, have) end }) + 12
  if cur and cap < 300 then
    local rank, need, npc, word, book, quest = PG.Rank(line0, skill, cap)
    if rank and need then
      local ready = skill >= need[2] and (Q.player.level or 1) >= (need[3] or 0)
      c:Card(mx, my, mw, 48, { sel = ready, fn = function() PG.GoRank(npc, quest, ready); HB.Soon() end, tip = { L("Without it your skill stops at %d.", cap) } })
      c:Icon(mx + 10, my + 9, 30, ICONS .. "INV_Misc_Book_09", true)
      c:Text(mx + 52, my + 8, mw - 62, L("Train %s", L[word]), 13, "gold")
      c:Text(mx + 52, my + 26, mw - 62, ready and L("Now: %s", book and D:Name("i" .. book) or quest and L("Quest: %s", PG.QuestName(quest)) or npc and PG.NpcName(npc) or L["a trainer"])
        or L("From skill %d and level %d - before your skill reaches %d", need[2], max(1, need[3] or 1), cap), 12, ready and "good" or "dim")
      my = my + 54
    end
  end
  if skill >= 300 then
    c:Text(mx, my, mw, L["300 - you're done with this one."], 13, "good")
    return my + 24, yy, max(1, tripBox(r0, rw))
  end
  if gather then
    for _, s in ipairs(PG.GatherSteps(line0, skill)) do
      c:Card(mx, my, mw, 48, { fn = not s.nodes and not s.fish and function() HB.Show("farm", "mobs") end or nil })
      if s.nodes then
        local names, zones = {}, {}
        for k, e in ipairs(s.nodes) do names[k] = D:Name("o" .. e.id) end
        for k = 1, min(4, #s.zones) do local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(s.zones[k][1]); zones[#zones + 1] = info and info.name or nil end
        c:Icon(mx + 10, my + 9, 30, PG.IconOf(s.nodes[1].item), true)
        c:Text(mx + 52, my + 8, mw - 160, s.from .. " - " .. s.to .. "  " .. table.concat(names, ", "), 13, "gold")
        c:Text(mx + 52, my + 26, mw - 160, table.concat(zones, ", "), 12, "dim")
        c:Button(mx + mw - 10, my + 12, 0, 24, L["Farm route"], function()
          for _, e in ipairs(s.nodes) do PG.FarmMat(e.item, 0, line0) end
        end, { right = true, tip = L["Puts these on EyeKneed's farm list, with a route"] })
      else
        c:Icon(mx + 10, my + 9, 30, ICONS .. (s.fish and "Trade_Fishing" or "INV_Misc_Pelt_Wolf_01"), true)
        c:Text(mx + 52, my + 8, mw - 62, s.from .. " - " .. s.to .. "  " .. (s.fish and L["Fish wherever you like"] or L("Beasts of level %d-%d", s.low, s.high)), 13, "gold")
        c:Text(mx + 52, my + 26, mw - 62, s.fish and L["Every catch can give a point. A lure helps where fish get away."] or L["Skin what you kill - grind mode finds you a place"], 12, "dim")
      end
      my = my + 54
    end
    return my, yy
  end
  -- (the step you picked: by its recipe and where it ends; a skill-up later it's still the same one)
  local pick
  for i, s in ipairs(rt.steps) do if st.pick and st.pick == s.spell .. ":" .. s.to then pick = i end end
  if st.pick and not pick then for i, s in ipairs(rt.steps) do if not pick and st.pick:match("^%d+") == tostring(s.spell) then pick = i end end end
  local rightTop = function() if HB.Right() then HB.Right().scroll:SetVerticalScroll(0) end end
  local function choose(i, s)
    return function()
      st.pick = pick ~= i and s.spell .. ":" .. s.to or nil
      st.mat = nil
      rightTop(); HB.Refresh()
    end
  end
  st.usedAt = nil
  for i, s in ipairs(rt.steps) do
    local make, click = stepMake(line0, s, skill, cap, have, cur ~= nil)
    local learn = PG.LearnText(s) or make and make.of and L("needs %s first", PG.RecipeName(make.spell, D.db.recipe[make.spell])) or nil
    local mats = {}
    for k, m in ipairs(PG.Mats(line0, s)) do if k <= 4 then mats[k] = floor(m[2] / max(1, s.crafts) + 0.99) .. " " .. D:Name("i" .. m[1]) end end
    local h = learn and 72 or 58
    -- (its recipe from a vendor: two buttons once a buying trip runs, on a line of their own)
    local bs = make and make.kind == "recipe" and Q.BuyTrip.Buttons(make.item, 1, "recipe", L["Buy the recipe"]) or nil
    if bs and #bs > 1 then h = h + 28 else bs = nil end
    local lit
    if st.mat then lit = PG.Uses(line0, s, st.mat); if lit then st.usedAt = st.usedAt or my end else lit = pick == i or not pick and i == 1 end
    local card = c:Card(mx, my, mw, h, { sel = lit, fn = choose(i, s), tip = { PG.RecipeName(s.spell, s.r), L("Turns yellow at %d, green at %d, grey at %d.", s.r.y, s.r.g, s.r.r), pick == i and L["Click: back to everything you need"] or L["Click: what it takes, on top of the list on the right"] } })
    c:Icon(mx + 10, my + 10, 36, PG.IconOf(s.r.m), true)
    c:Text(mx + 58, my + 8, mw - 140, PG.RecipeName(s.spell, s.r), 13, "gold")
    c:Text(mx + mw - 10, my + 8, 80, L("about %d", s.crafts), 12, "accent", { right = true })
    local bw = 0
    if bs then
      local list = {}
      for k, b in ipairs(bs) do list[k] = { b[1], function() b[2](); HB.Soon() end, look = tripLook(b) } end
      local last = flow(c, mx + 58, my + (learn and 74 or 60), mw - 66, list)
      local more = last - my - (learn and 74 or 60)
      if more > 0 then h = h + more; card:SetHeight(h) end
    elseif make then
      bw = c:Button(mx + mw - 8, my + 29, 0, 22, PG.CraftText(make), click, { right = true, dim = make.kind == "short" or make.kind == "busy", sel = make.kind == "craft" or make.kind == "part" or make.kind == "run" or (make.kind == "train" or make.kind == "recipe") and s.from <= skill, tip = PG.CraftTip(make, line0) }) + 8
    end
    c:Text(mx + 58, my + 24, mw - 68 - bw, L("%d to %d", s.from, s.to), 12, "text")
    c:Text(mx + 58, my + 39, mw - 68 - bw, table.concat(mats, ", "), 12, "dim")
    if learn then c:Text(mx + 58, my + 54, mw - 68, learn, 12, "accent") end
    my = my + h + 6
  end
  if #rt.steps > 0 then
    local _, h = c:Text(mx, my + 2, mw, L("About %d crafts, parts included, and about %s if you bought every material and recipe. Skill-ups are luck: the numbers are averages.", rt.all, PG.Coin(rt.money))
      .. (rt.guess > 0.3 and " " .. L["Many of these prices are guesses (?). Scan the auction house with EyeKneed or Auctionator and the ways are worked out with real ones."] or ""), 12, "dim", { wrap = true })
    my = my + h + 10
  end
  if rt.to < 300 then
    local _, h = c:Text(mx, my, mw, L("From %d on there's no recipe a trainer or vendor sells: look for recipes that drop or need a reputation.", rt.to), 12, "dim", { wrap = true }); my = my + h + 8
  end
  -- everything it takes, in the order you use it; the step you picked on top
  local box = tripBox(r0, rw)
  local ry = box
  local shop = #rt.steps > 0 and PG.Shopping(line0, rt.steps) or {}
  if #shop > 0 then
    r0:Text(12, box + 11, rw - 24, L["Everything you need"], 13, "accent")
    ry = box + 33
    local function mat(m, key, lit)
      ry = ry + matLine(r0, 3, ry, rw - 6, m, line0, key, { have = have, lit = lit, sel = st.mat == m[1], tip = L["Click: shows the steps that use it"], fn = function()
        st.mat = st.mat ~= m[1] and m[1] or nil
        HB.Refresh()
        -- (the first of them in sight)
        if st.mat and st.usedAt then HB.ScrollTo(st.usedAt - 8) end
      end })
    end
    local function head(s) r0:Text(12, ry + 4, rw - 24, L("%d to %d", s.from, s.to) .. "  " .. PG.RecipeName(s.spell, s.r), 12, "dim"); ry = ry + 22 end
    local s = pick and rt.steps[pick]
    if s then
      r0:Text(12, ry + 2, rw - 24, L("For %s", PG.RecipeName(s.spell, s.r)), 12, "gold"); ry = ry + 20
      for _, m in ipairs(PG.StepMats(line0, s)) do mat(m, s.spell .. ":" .. s.to, true) end
      r0:Text(12, ry + 8, rw - 24, L["The whole way"], 12, "accent"); ry = ry + 28
    end
    local at
    for _, m in ipairs(shop) do
      if m.step ~= at then at = m.step; head(rt.steps[at]) end
      mat(m, "all")
    end
    ry = ry + 5
    r0:Card(0, box, rw, ry - box, { under = true })
  end
  return my, yy, ry
end })

-- what the search box finds: every reputation of the list, also by what it sells for you
local function repFinds()
  local out = {}
  local group
  for _, b in ipairs(FM.found or {}) do
    if b.head then group = b.head
    else
      local s = FM.Standing(b.fac)
      local e = { fac = b.fac, name = FM.FacName(b.fac), right = L[Q.Gear.STANDING[s or 3]], sub = #b.items > 0 and L["Gear for your spec"] .. ": " .. HB.Items(#b.items) or group, more = { group } }
      for _, x in ipairs(b.items) do e.more[#e.more + 1] = GG.Name(x.e.id) end
      out[#out + 1] = e
    end
  end
  return out
end
HB.Page({ key = "rep", title = "Reputation", icon = ICONS .. "INV_Misc_Ribbon_01", split = 268, head = 88, leave = function() HB.Find.Hide() end, draw = function(c, w, _, s, sw, top)
  HB.Find.Box({ key = "rep", x = 0, y = 52, w = sw - 6, hint = L["Search reputations"], none = L["No reputation by that name"], list = repFinds, pick = function(e)
    local st = HB.St("rep")
    st.fac = e.fac
    HB.canvasTop(); HB.Refresh()
    -- (the list goes along: what you picked is in sight)
    if HB.Side() and st.at then HB.Side():ScrollTo(st.at - 60) end
  end })
  top:Head(L["Reputation"], L["Pick any reputation and the route raises it. The ones with gear for your spec come first."], HB.W - HB.NAV - 36)
  return repPage(c, w, 0, HB.St("rep"), s, sw)
end })

-- ------------------------------------------------------------------ Secrets
-- (done: a green box, not possible for you: a red one, the rest as ever)
local STATE_LOOK = { done = { line = GREEN, fill = { 0.05, 0.16, 0.07 } }, no = { line = { 0.8, 0.2, 0.16 }, fill = { 0.2, 0.06, 0.05 } } }
HB.Page({ key = "secrets", title = "Secrets", icon = ICONS .. "INV_Misc_Book_11", draw = function(c, w)
  local S = Q.Secrets
  local xm = Q.char.xmode
  local tabs = {}
  if xm and xm ~= "all" then tabs[1] = { L["Leave secrets mode"], function() S.Mode(nil); HB.Soon() end } end
  tabs[#tabs + 1] = { xm == "all" and L["Leave secrets mode"] or L["Route all secrets"], function() S.Mode(xm ~= "all" and "all" or nil); HB.Soon() end, xm == "all" }
  c:Tabs(w, 0, tabs)
  local y = c:Head(L["Secrets"], xm and L("Secrets mode: %s", S.ModeName(xm)) or L["Secrets stay out of your route unless your mode has them. Pick one, or all of them, and the route does only that."], w)
  local cw = floor((w - 8) / 2)
  for _, g in ipairs(S.GROUPS) do
    local list = {}
    for _, e in ipairs(S.LIST) do
      local grp = e.solved == false and "unsolved" or e.group or "gear"
      if grp == g[1] then list[#list + 1] = e end
    end
    if #list > 0 then
      c:Text(0, y + 4, w, L[g[2]], 13, "accent"); y = y + 26
      for i, e in ipairs(list) do
        local x, yy = ((i - 1) % 2) * (cw + 8), y + floor((i - 1) / 2) * 48
        local ok = S.Can(e)
        local state, why = S.State(e)
        local on = xm == e.key
        local look = STATE_LOOK[state]
        c:Card(x, yy, cw, 43, { sel = on, fill = look and look.fill, line = look and look.line, tip = function() return S.TipLines(e, not ok and why or nil, on and L["Secrets mode is on for this one - click to leave it"] or ok and L["Click: the route does only this secret"] or L["Can't be routed for you right now"]) end,
          fn = function() if on then S.Mode(nil) elseif ok then S.Mode(e.key) end HB.Soon() end,
          right = not e.got and function() S.MarkDone(e.key, not (Q.char.secretDone and Q.char.secretDone[e.key])); HB.Soon() end or nil })
        c:Icon(x + 9, yy + 7, 28, S.Icon(e), true, { grey = not ok and state ~= "done" })
        c:Text(x + 48, yy + 7, cw - 56, L[e.name], 12, on and "gold" or ok and "text" or "dim")
        c:Text(x + 48, yy + 24, cw - 56, (why and why .. (e.reward and "  -  " or "") or "") .. (e.reward and L[e.reward] or ""), 12, "dim")
      end
      y = y + ceil(#list / 2) * 48 + 6
    end
  end
  return y
end })

-- ------------------------------------------------------------------ Options: the options window, inside this one
HB.Page({ key = "options", title = "Options", icon = ICONS .. "INV_Misc_Gear_01", order = 99, embed = function(host)
  local f = Q.OptionsFrame()
  T.Embed(f, host)
  f:Show()
  f:UpdateMeta()
end, leave = function() local f = Q.OptionsFrame(true); if f then f.byHub = true; f:Hide(); f.byHub = false end end })

