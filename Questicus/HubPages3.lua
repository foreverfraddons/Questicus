-- The big window's Attunements and Class pages (user 2026-12-22: "We need an attunement tabs ... Look to the addon Attune ... use a
-- simular layout for that page, We also need a class tab that is unique to each person based on their class show all class
-- based quests"). On the left what there is and how far you are, on the right its steps from top to bottom: boxes joined by
-- lines, green when done. What they show: Attune.lua.
local Q = Questicus
local L = Q.L
local T = Q.T
local D = Q.Data
local QS = Q.Quests
local HB = Q.Hub
local GG = Q.GearGuide
local GD = Q.Guide
local AT = Q.Attune
local K = T.Kit
local floor, max, min = math.floor, math.max, math.min
local ICONS = "Interface\\Icons\\"
local GREEN = { 0.25, 1, 0.35 }
local LINE = { 0.42, 0.4, 0.38 }

-- ------------------------------------------------------------------ steps as a tree
local function zoneOf(keys)
  -- (where the arrow would lead: the nearest)
  local p = Q.Planner.NearestOf(keys)
  local m = p and D:MapPos(p)
  local i = m and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(m)
  return i and i.name or nil
end
local function nameOf(keys)
  if not (keys and keys[1]) then return nil end
  local k = #keys > 1 and select(2, Q.Planner.NearestOf(keys)) or keys[1]
  return D:Name(k)
end
-- names in the game's own language where it has them
local function placeOf(e)
  local n = e.zone and C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(e.zone)
  return type(n) == "string" and not Q.Secret(n) and n ~= "" and n or e.name
end
local function whatOf(e)
  local n = e.item and Q.GetItemInfo(e.item)
  local q = not e.item and e.goal and QS:Info(e.goal[AT.Side()])
  return n or e.free and L["No attunement"] or q and q.title or e.what
end
HB.PlaceOf, HB.WhatOf = placeOf, whatOf
-- (a boss or an item: the game's own name for it)
local function stepTitle(t)
  if t.boss then return D:Name("c" .. t.boss) or t.title end
  if t.rep then return Q.Farm.FacName(t.rep) .. ": " .. L[Q.Gear.STANDING[t.stand] or "Friendly"] end
  return t.named and Q.GetItemInfo(t.item or t.named) or L[t.title]
end
-- (QS:Info leaves out quests that aren't for the route)
local function titleOf(id, info) return info and info.title or D:LocalName("q" .. id) or (D:Quest(id) or {})[1] or "?" end
-- (asked from another window while this one is closed: in the chat)
local function say(text, sec) if not HB.Say(text, sec) then Q:Print(text) end end
-- why step n can't be started yet (everything it needs is a step of its own before it: Attune.lua), and: is there a way there all the same?
local function whyNot(n, shut)
  if shut then return L["not open yet"] end
  local info = QS:Info(n.id)
  if info and (Q.player.level or 1) < (info.min or 1) then return L("needs level %d", info.min) end
  -- (one the route leaves out - a raid's, say: who gives it. Else its giver had nothing for you, and nobody knows what is missing)
  local rep = info and QS.RepBlock(n.id, info.givers)
  -- (somebody hostile: no use going there)
  return not info and "" or rep or L["not offered yet"], rep == nil
end
-- the arrow to who gives a quest the route can't take; false: no spot known
local function leadGiver(id)
  local info = QS:Info(id)
  local best, who = Q.Planner.NearestOf(info and info.givers or D:Givers(id) or {})
  if best then return GG.WayTo(best, D:Name(who)) ~= false end
  local a = (D:QuestExtra(id) or {})[11]
  local dn = type(a) == "number" and a > 0 and D:Dungeon(a)
  if dn then HB.LeadTo(a, GG.AreaName(a) or dn[1]); return true end
  return false
end
local leadHand
-- a click: the route goes to quest `id` first. `nxt`: the chain's next step - one the route can't do is led to by the arrow, too low a
-- level is said. class: a class quest (the option that keeps them out of the route goes on)
local function goQuest(id, nxt, class)
  if class and not Q.prefs.classQuests then Q.prefs.classQuests = true; QS.cache = {}; Q:Send("QC_PREFS_CHANGED") end
  local info = nxt and nxt.id and QS:Info(nxt.id)
  if nxt and nxt.kind == "hand" then leadHand(nxt.step)
  elseif nxt and nxt.wait and info and (Q.player.level or 1) < (info.min or 1) then
    -- (too low: said, and it comes first as soon as you can - the route levels you up until then)
    say(titleOf(nxt.id, info) .. ": " .. whyNot(nxt), 6)
    if Q.char.focus ~= (id or nxt.id) then
      if Q.char.today == "menu" then Q.Today.Quests() end
      GG.FocusOnly(id or nxt.id)
    end
  elseif nxt and nxt.wait then
    local why, way = whyNot(nxt)
    way = way and leadGiver(nxt.id)
    local name = titleOf(nxt.id, QS:Info(nxt.id))
    say(way and L("%s: the arrow leads you to who gives it.", name) .. (why ~= "" and " (" .. why .. ")" or "") or name .. ": " .. (why ~= "" and why or L["nobody knows yet where it starts"]), 6)
  elseif id or nxt and nxt.id then GG.FocusOnly(id or nxt.id) end
  HB.Soon()
end
-- a quest from any other page that can't be begun yet: its first step. false: nothing stands in its way
function HB.StepFirst(id)
  local _, nxt, goal = AT.Quest(id)
  if not nxt or nxt.kind == "quest" and not nxt.wait then return false end
  goQuest(goal or id, nxt, false)
  return true
end
local STATE = { done = "done", log = "in your log", now = "can get now", later = "not yet" }
local function questTip(n)
  local info = QS:Info(n.id)
  local x = D:QuestExtra(n.id) or {}
  local t = { titleOf(n.id, info) }
  t[#t + 1] = n.skipped and L["You did it another way."] or L[STATE[n.state]]
  local g, e = info and info.givers or D:Givers(n.id) or {}, info and info.enders or D:Enders(n.id) or {}
  local gz, ez = zoneOf(g), zoneOf(e)
  if #g > 0 then t[#t + 1] = L("From: %s", nameOf(g) .. (gz and " - " .. gz or "")) end
  if #e > 0 then t[#t + 1] = L("Hand in: %s", nameOf(e) .. (ez and " - " .. ez or "")) end
  local how = GD.HowText and GD.HowText(n.id)
  if how and how ~= "" then t[#t + 1] = how end
  local taught = {}
  for _, sp in ipairs(D.Teaches(n.id)) do taught[#taught + 1] = sp.name end
  if #taught > 0 then t[#t + 1] = L("Teaches: %s", table.concat(taught, ", ")) end
  local dn = type(x[11]) == "number" and x[11] > 0 and D:Dungeon(x[11])
  if dn then t[#t + 1] = L("In %s: bring a group.", GG.AreaName(x[11]) or dn[1]) elseif info and info.elite then t[#t + 1] = L["Elites: bring a group."] end
  if info then t[#t + 1] = L("Level %d, from level %d", info.level, info.min) end
  if n.state == "later" and info then
    local why = QS.RepBlock(n.id, info.givers)
    if why then t[#t + 1] = why end
    -- (what comes before it but isn't in the picture: another chain's quest)
    for _, l in ipairs({ x[3] or {}, x[4] or {} }) do
      local miss, any
      for _, q in ipairs(l) do
        q = math.abs(q)
        if QS.done[q] then any = true end
        local shown; for _, p in ipairs(n.parents) do if p.id == q then shown = true end end
        if not shown and D:Quest(q) then miss = miss or q end
      end
      if miss and not any and #n.parents == 0 then t[#t + 1] = L("Needs first: %s", titleOf(miss)) end
    end
  end
  if n.many and n.state ~= "done" then t[#t + 1] = L("One of %d quests like this is enough.", n.many) end
  if n.state ~= "done" and n.click then t[#t + 1] = L["Click: the route goes there first"] elseif n.lead_ then t[#t + 1] = L["Click: lead me there"] end
  return t
end
local function handTip(n)
  local s = n.step
  local t = { stepTitle(s), L[STATE[n.state]], L[s.text] }
  if s.from then t[#t + 1] = L("From: %s", s.from) end
  if s.lost then t[#t + 1] = s.from and L["nobody knows yet where it is"] or L["Nobody has recorded yet where it comes from."] end
  if n.state ~= "done" and s.rep then t[#t + 1] = L["Click: farm this reputation"] elseif n.state ~= "done" and (s.area or s.npc or s.keys) then t[#t + 1] = L["Click: lead me there"] end
  return t
end
leadHand = function(s)
  if s.rep then
    if not Q.Farm.BestWay(s.rep) then say(stepTitle(s) .. ": " .. L["nothing Questicus can lead you to for it yet"], 6); return end
    return Q.Farm.Rep(s.rep, s.stand)
  end
  if s.keys then
    local bp, k = Q.Planner.NearestOf(s.keys)
    if bp then return GG.WayTo(bp, D:Name(k)) end
  end
  if s.lost and s.from then return say(stepTitle(s) .. ": " .. L("From: %s", s.from) .. ". " .. L["nobody knows yet where it is"], 6) end
  if s.lost then return say(stepTitle(s) .. ": " .. L["Nobody has recorded yet where it comes from."], 6) end
  if s.npc then
    local bp = Q.Planner.NearestPoint(D:Points("c" .. s.npc))
    if bp then return GG.WayTo(bp, stepTitle(s)) end
  end
  if s.area then local dn = D:Dungeon(s.area); return HB.LeadTo(s.area, GG.AreaName(s.area) or dn and dn[1]) end
end
-- draws rows of steps from y on, w wide; returns the y under them and where the next step is
-- o = { shut = not open in the game yet, class = class quests }
function HB.Tree(c, y, w, rows, nxt, o)
  -- (room between the boxes, for the lines: user 2026-12-24 "in the right space it out a little bit")
  local BH, GAP, SIDE, UNDER = 46, 32, 18, 14
  local shut, class = o and o.shut, o and o.class
  local at, hot = {}, nil
  -- (the lines first: the boxes lie on them)
  local yy = y
  for _, row in ipairs(rows) do
    local n = #row
    local bw = n == 1 and min(320, w) or floor((w - (min(n, 3) - 1) * SIDE) / min(n, 3))
    -- (more than three side by side: a second line)
    local lines = math.ceil(n / 3)
    for i, s in ipairs(row) do
      local l = floor((i - 1) / 3)
      local inLine = min(3, n - l * 3)
      local x0 = floor((w - (inLine * bw + (inLine - 1) * SIDE)) / 2)
      at[s] = { x = x0 + ((i - 1) % 3) * (bw + SIDE), y = yy + l * (BH + UNDER), w = bw, up = l > 0 and UNDER or GAP }
    end
    yy = yy + lines * (BH + UNDER) - UNDER + GAP
  end
  for _, row in ipairs(rows) do
    for _, s in ipairs(row) do
      local a = at[s]
      for _, p in ipairs(s.parents) do
        local b = at[p]
        if b then
          local col = p.state == "done" and GREEN or LINE
          local x1, x2 = b.x + floor(b.w / 2), a.x + floor(a.w / 2)
          local y1, y2 = b.y + BH, a.y
          local mid = y2 - floor(a.up / 2)
          c:Rect(x1 - 1, y1, 2, max(1, mid - y1), col, 0.9, true)
          if x1 ~= x2 then c:Rect(min(x1, x2) - 1, mid - 1, math.abs(x2 - x1) + 2, 2, col, 0.9, true) end
          c:Rect(x2 - 1, mid, 2, max(1, y2 - mid), col, 0.9, true)
        end
      end
    end
  end
  for _, row in ipairs(rows) do
    for _, s in ipairs(row) do
      local a = at[s]
      local done, now = s.state == "done", s.state == "log" or s.state == "now"
      if s == nxt then hot = a.y end
      local title, sub, icon, fn
      if s.kind == "quest" then
        local info = QS:Info(s.id)
        title = titleOf(s.id, info)
        local g = info and info.givers or D:Givers(s.id) or {}
        local e = s.state == "log" and (info and info.enders or D:Enders(s.id)) or nil
        local z = zoneOf(e or g)
        sub = s.skipped and L["done another way"] or (nameOf(e or g) or "") .. (z and ", " .. z or "")
        if s.wait or shut then local why = whyNot(s, shut); if why ~= "" then sub = why end end
        icon = s.state == "log" and "Interface\\GossipFrame\\ActiveQuestIcon" or "Interface\\GossipFrame\\AvailableQuestIcon"
        -- (one you can do now: that one, whatever else comes next)
        fn = not done and not shut and function() goQuest(info and s.id or nil, not now and (s.wait and s or nxt) or nil, class) end or nil
        s.click = fn ~= nil and not s.wait
        s.lead_ = fn ~= nil and s.wait and select(2, whyNot(s)) or false
      else
        title, sub = stepTitle(s.step), s.step.area and (GG.AreaName(s.step.area) or (D:Dungeon(s.step.area) or {})[1]) or zoneOf(s.step.keys or s.step.npc and { "c" .. s.step.npc }) or ""
        if s.step.rep then sub = L("%s to go", Q.Farm.Num((Q.Farm.ToGo(s.step.rep, s.step.stand)))) elseif s.step.lost then sub = L["nobody knows yet where it is"] end
        local _, ic = K.ItemLook(s.step.item or s.step.icon or 0)
        icon = s.step.rep and ICONS .. "INV_Misc_Ribbon_01" or ic
        fn = not done and not shut and (s.step.area or s.step.npc or s.step.rep or s.step.keys or s.step.lost) and function() leadHand(s.step); HB.Soon() end or nil
      end
      c:Card(a.x, a.y, a.w, BH, { line = done and GREEN or s == nxt and "accent" or nil, sel = s == nxt, fill = done and { 0.06, 0.16, 0.08 } or nil,
        fn = fn, tip = function() return s.kind == "quest" and questTip(s) or handTip(s) end })
      if done then c:Icon(a.x + 9, a.y + 12, 22, "Interface\\RaidFrame\\ReadyCheck-Ready")
      else c:Icon(a.x + 9, a.y + 11, 24, icon, s.kind ~= "quest" and true or nil, { grey = not now and not s.wait, alpha = (now or s == nxt) and 1 or 0.6 }) end
      local col = done and "good" or s == nxt and "gold" or now and "text" or "dim"
      -- (three side by side: the whole name on two lines, who and where on the mouse)
      if a.w < 200 then c:Text(a.x + 42, a.y + 7, a.w - 48, title, 12, col, { wrap = true, lines = 2 })
      else
        c:Text(a.x + 42, a.y + 7, a.w - 50, title, 13, col)
        c:Text(a.x + 42, a.y + 26, a.w - 50, sub, 12, s.wait and "accent" or "dim")
      end
    end
  end
  return yy, hot
end
-- the head of the right side: what it is, how far, a button; returns the y under it
local function head(c, w, title, sub, text, done, total, btn, fn, sel, tip)
  local tw = w - 28
  c:Text(14, 12, btn and w - 210 or tw, title, 16, "gold")
  c:Text(14, 34, btn and w - 210 or tw, sub, 12, "accent")
  if btn then c:Button(w - 12, 14, 0, 28, btn, fn, { right = true, sel = sel, tip = tip }) end
  local y = 56
  if text then local _, h = c:Text(14, y, tw, text, 12, "text", { wrap = true }); y = y + h + 10 end
  c:Bar(14, y + 4, tw - 78, total > 0 and done / total or 0, 7, done >= total and "good" or "accent")
  c:Text(w - 14, y, 74, L("%d of %d", done, total), 12, done >= total and "good" or "dim", { right = true })
  y = y + 24
  c:Card(0, 0, w, y, { under = true })
  return y + 16
end
-- what a class chain asks for, before you start it (ClassNeeds.lua); returns the y under it
local function prep(c, y, w, rows)
  local CN = Q.ClassNeeds
  local list, gold = CN.Of(rows)
  if #list == 0 and gold == 0 then return y, false end
  local y0, open, sum, buy = y, 0, 0, 0
  for _, x in ipairs(list) do
    if x.left > 0 then
      open = open + 1
      local p = GG.Sellable(x.item) and GG.OnSale(x.item)
      if p then sum = sum + p * x.left end
      if GG.Sellable(x.item) then buy = buy + 1 end
    end
  end
  c:Text(14, y + 10, w - 220, L["Get these first"], 14, "gold")
  c:Text(14, y + 33, w - 28, open > 0 and L["The quests of this chain ask for them. With them in your bags you do it in one go."] or L["You have everything this chain asks for."], 12, open > 0 and "dim" or "good")
  if buy > 0 and _G.EyeKneed then
    c:Button(w - 12, y + 8, 0, 22, L["All on the shopping list"], function() CN.ShopAll(list) end, { right = true, tip = { L["All on the shopping list"], L["Puts what is missing on EyeKneed's shopping list"], sum > 0 and L("Auction house: about %s", Q.ProfGuide.Coin(sum)) or false } })
  end
  y = y + 54
  for _, x in ipairs(list) do
    local name, icon, q, there = K.ItemLook(x.item)
    if not there then HB.loading = true end
    local names, seen = {}, {}
    for _, id in ipairs(x.quests) do local t = titleOf(id, QS:Info(id)); if not seen[t] then seen[t] = true; names[#names + 1] = t end end
    c:Rect(14, y, w - 28, 1, "line", 0.5)
    c:Card(8, y + 1, w - 16, 36, { flat = true, item = x.item, tip = { L("For: %s", table.concat(names, ", ")) } })
    c:Icon(14, y + 5, 28, icon, q)
    c:Text(52, y + 5, w - 250, name, 13, q)
    c:Text(52, y + 21, w - 250, L("For: %s", table.concat(names, ", ")) .. (x.bank > 0 and "  -  " .. L("%d in your bank", x.bank) or ""), 11, "dim")
    c:Text(w - 112, y + 12, 80, L("%d of %d", min(x.have, x.need), x.need), 12, x.left == 0 and "good" or "text", { right = true })
    if x.left > 0 then c:Button(w - 12, y + 8, 88, 22, L["Get it"], function() CN.Go(x.item, x.left) end, { right = true, tip = { L["Get it"], L["Shows the ways to it: auction house, who sells it, who drops it, or its materials."] } })
    else c:Icon(w - 32, y + 10, 18, "Interface\\RaidFrame\\ReadyCheck-Ready") end
    y = y + 38
  end
  if gold > 0 then
    local mine = GetMoney and GetMoney() or 0
    if Q.Secret(mine) or type(mine) ~= "number" then mine = 0 end
    c:Rect(14, y, w - 28, 1, "line", 0.5)
    c:Icon(19, y + 7, 18, Q.MEDIA .. "qi_coin")
    c:Text(52, y + 9, w - 200, L["Gold for the quest giver"], 13, "gold")
    c:Text(w - 14, y + 9, 140, Q.ProfGuide.Coin(gold), 12, mine >= gold and "good" or "text", { right = true })
    y = y + 32
  end
  c:Card(0, y0, w, y - y0 + 4, { under = true, line = open > 0 and "accent" or GREEN })
  return y + 20, open > 0
end
-- the first time a chain is shown its next step is in sight, not the first of twenty done ones
local function jump(st, key, hot)
  if st.shown == key then return end
  st.shown = key
  Q.After(0, function() if hot and hot > 330 then HB.ScrollTo(hot - 160) else HB.ScrollTo(0) end end)
end

-- ------------------------------------------------------------------ Attunements
HB.GoQuest, HB.LeadHand = goQuest, leadHand
HB.Page({ key = "attune", order = 5.5, title = "Attunements", icon = ICONS .. "INV_Misc_Key_13", split = 268, head = 52, enter = function(key)
  local st = HB.St("attune")
  if type(key) == "string" and AT.ByKey(key) then st.pick = key end
  st.shown = nil
end, draw = function(c, w, _, s, sw, top)
  local st = HB.St("attune")
  top:Head(L["Attunements"], L["What opens the raids and dungeons of WoW: Forever: attunements and keys, step by step."], HB.W - HB.NAV - 36)
  local yy, cur, data = 0, nil, {}
  for _, e in ipairs(AT.LIST) do
    data[e.key] = AT.Get(e)
    if e.key == st.pick then cur = data[e.key] end
  end
  cur = cur or data.ony
  local was
  for _, e in ipairs(AT.LIST) do
    local a = data[e.key]
    if was ~= (e.raid or false) then
      was = e.raid or false
      s:Text(2, yy + 4, sw, e.raid and L["Raids"] or L["Dungeon keys"], 12, "accent"); yy = yy + 24
    end
    local shut = e.open == false
    s:Card(0, yy, sw, 48, { sel = a == cur, fn = function() st.pick = e.key; HB.canvasTop(); HB.Refresh() end, line = a.all and GREEN or nil, tip = { placeOf(e), whatOf(e) } })
    local ic
    if e.icon then local _, i = K.ItemLook(e.icon); ic = i end
    s:Icon(8, yy + 9, 30, ic or ICONS .. "INV_Misc_Key_13", true, { grey = shut })
    s:Text(48, yy + 7, sw - 104, placeOf(e), 12, shut and "dim" or a == cur and "gold" or "text")
    s:Text(48, yy + 24, sw - 104, shut and L["not open yet"] or whatOf(e), 12, "dim")
    if a.all then s:Icon(sw - 30, yy + 15, 18, "Interface\\RaidFrame\\ReadyCheck-Ready")
    elseif not shut then s:Text(sw - 9, yy + 16, 48, e.free and L("level %d", e.lv) or (a.total > 0 and floor(a.done / a.total * 100) or 0) .. "%", 12, a.done > 0 and "accent" or "dim", { right = true }) end
    yy = yy + 52
  end
  local e = cur.e
  local sub = { whatOf(e) }
  if e.raid then sub[#sub + 1] = L("%d players", e.size) end
  sub[#sub + 1] = e.raid and L("Level %s", e.lv) or L("from level %d", e.lv)
  local btn, fn, on, tip
  if not cur.all and e.open ~= false then
    local n = cur.next
    if n and n.kind == "hand" and (n.step.area or n.step.npc or n.step.rep or n.step.keys) then btn, fn = L["Lead me there"], function() leadHand(n.step); HB.Soon() end
    elseif cur.goal and n and n.kind == "quest" then
      on = AT.Focused(cur.rows)
      btn = on and L["Stop"] or L["Lead me through it"]
      fn = function() if on then Q.Tracker:Focus(Q.char.focus); HB.Soon() else goQuest(cur.goal, n) end end
      tip = L["The route does this whole chain first, from the step you're on to the last."]
    end
  end
  local y = head(c, w, placeOf(e), table.concat(sub, "  -  "), L[e.text] .. (not e.free and not e.said and e.open ~= false and " " .. (e.per == "you" and L["Everybody needs it."] or L["One in the group is enough."]) or ""), cur.done, cur.total, btn, fn, on, tip)
  if e.goal and #cur.rows == 0 then c:Text(0, y, w, L["Its quests aren't in ForeverDB yet."], 12, "dim"); return y + 24, yy end
  local hot
  y, hot = HB.Tree(c, y, w, cur.rows, not cur.all and e.open ~= false and cur.next or nil, { shut = e.open == false })
  -- what you get, at the end of it
  if e.item then
    local nm, icon, q, there = K.ItemLook(e.item)
    if not there then HB.loading = true end
    local bw = min(320, w)
    local x = floor((w - bw) / 2)
    if #cur.rows > 0 then c:Rect(x + floor(bw / 2) - 1, y - 20, 2, 20, cur.all and GREEN or LINE, 0.9) end
    c:Card(x, y, bw, 50, { item = e.item, line = cur.got and GREEN or q, fill = cur.got and { 0.06, 0.16, 0.08 } or nil })
    c:Icon(x + 10, y + 9, 32, icon, q)
    c:Text(x + 52, y + 9, bw - 60, nm, 13, q)
    c:Text(x + 52, y + 27, bw - 60, cur.got and L["you have it"] or cur.qdone and L["quest done, but it isn't in your bags or bank"] or placeOf(e), 12, cur.got and "good" or "dim")
    y = y + 60
  end
  jump(st, e.key, hot)
  return y, yy
end })

-- ------------------------------------------------------------------ your class
local function className()
  local ok, n = pcall(UnitClass, "player")
  return ok and type(n) == "string" and not Q.Secret(n) and n ~= "" and n or L["Your class"]
end
-- the quests of a chain that count for you: ways you didn't take are left out with all that comes after them, and of quests
-- that shut each other out one counts (a quest's own list says what shuts it - often a one-way thing); { ids }, first to last
local function counted(a)
  local ids, out, had = {}, {}, {}
  for _, row in ipairs(a.rows) do
    for _, n in ipairs(row) do
      -- (the steps before a class quest are another quest's business)
      local off = n.skipped
      for _, e in ipairs(n.id and (D:QuestExtra(n.id) or {})[5] or {}) do if had[e] then off = true end end
      if not off and #n.parents > 0 then
        off = true
        for _, p in ipairs(n.parents) do if not out[p] then off = false end end
      end
      if off then out[n] = true
      elseif n.id and not n.lead then
        ids[#ids + 1] = n.id
        had[n.id] = true
      end
    end
  end
  return ids
end
-- what a chain teaches or gives (the last quest's first): { { icon, name, spell } or { item } ... }. Of two ways both sides'
-- items are shown until you take one
local function gives(a, only)
  local out, seen = {}, {}
  local ids = only or {}
  for _, row in ipairs(a and a.rows or {}) do for _, n in ipairs(row) do if n.id and not n.skipped and not n.lead then ids[#ids + 1] = n.id end end end
  for i = #ids, 1, -1 do
    local id = ids[i]
    -- (a spell: the game says it once it has the quest loaded, ClassData.lua until then)
    for k, sp in ipairs(D.Teaches(id)) do
      if not seen["s" .. sp.name] then seen["s" .. sp.name] = true; table.insert(out, k <= #out + 1 and k or #out + 1, { icon = sp.icon, name = sp.name, spell = true }) end
    end
    -- (what the game or ForeverDB says you choose from and get; else the plain list of its rewards)
    local r = QS.Rewards(id)
    local l = {}
    for k = 3, 4 do for _, it in ipairs(r and type(r[k]) == "table" and r[k] or {}) do l[#l + 1] = it end end
    if #l == 0 then
      for _, it in ipairs(D.rewards and D.rewards[id] or {}) do l[#l + 1] = it end
    end
    for _, it in ipairs(l) do
      local rec = type(it) == "number" and it > 100 and D:Item(it)
      -- (class 12: only for the next quest)
      if rec and rec[5] ~= 12 and not seen[it] and #out < 21 then seen[it] = true; out[#out + 1] = { item = it } end
    end
  end
  return out
end
-- the names of the spells in such a list
local function lessons(g) local t = {}; for _, e in ipairs(g) do if e.spell then t[#t + 1] = e.name end end return #t > 0 and L("Teaches: %s", table.concat(t, ", ")) or nil end
-- (the same for a list of quests: ClassPick.lua's card)
function HB.ClassGives(ids) return gives(nil, ids) end
-- the XP (at your level) and copper of a whole chain. 3rd: some of the XP is an estimate; 4th: how many quests nobody knows
-- the rewards of yet
local function totals(a)
  local xp, copper, guess, dark = 0, 0, false, 0
  for _, id in ipairs(counted(a)) do
    local x, known = QS.RewardXP(id, Q.player.level or 1)
    xp, copper = xp + (x or 0), copper + (QS.RewardMoney(id) or 0)
    if not known then guess = true end
    if not QS.RewardKnown(id) then dark = dark + 1 end
  end
  return xp, copper, guess, dark
end
-- under the chain you picked in the list: what all of it brings; returns how high it is
local function brings(s, y, sw, a)
  local y0 = y
  local xp, copper, guess, dark = totals(a)
  local function line(name, value)
    s:Text(12, y, 110, name, 12, "dim"); s:Text(sw - 9, y, sw - 130, value, 12, "text", { right = true }); y = y + 18
  end
  if (Q.player.level or 1) < 60 then line(L["Total XP"], (guess and "~" or "") .. ((BreakUpLargeNumbers and BreakUpLargeNumbers(xp)) or tostring(xp))) end
  -- (some of its quests unknown: at least this much)
  line(L["Total gold"], copper > 0 and Q.ProfGuide.Coin(copper) .. (dark > 0 and "+" or "") or dark > 0 and L["not known yet"]
    -- (at 60 the game may pay gold in place of the XP: nothing said)
    or (Q.player.level or 1) >= 60 and "-" or L["none"])
  D.AskQuests(a.ch.ids)
  local g, k = gives(a), 0
  local taught = lessons(g)
  if taught then local _, h = s:Text(12, y, sw - 24, taught, 12, GREEN, { wrap = true }); y = y + h + 5 end
  local per = floor((sw - 20) / 34)
  for _, e in ipairs(g) do
    if e.item then
      if k == 0 then s:Text(12, y, sw - 24, L["Rewards"], 12, "dim"); y = y + 18 end
      local x, yy = 10 + (k % per) * 34, y + floor(k / per) * 34
      local _, icon, q, there = K.ItemLook(e.item)
      if not there then HB.loading = true end
      s:Card(x, yy, 32, 32, { flat = true, item = e.item })
      s:Icon(x + 2, yy + 2, 28, icon, q)
      k = k + 1
    end
  end
  y = y + math.ceil(k / per) * 34
  if dark > 0 then
    local _, h = s:Text(12, y + 2, sw - 24, L("Rewards of %d of its quests aren't known yet. They fill in when you see the quest in the game.", dark), 11, "dim", { wrap = true })
    y = y + h + 6
  end
  return y + 6 - y0
end
HB.Page({ key = "class", order = 5.6, title = className, icon = ICONS .. "INV_Misc_Book_09", split = 268, head = 52, enter = function() HB.St("class").shown, HB.St("class").fold = nil, nil end, draw = function(...) return AT.WithClass(function(off, c, w, _, s, sw, top)
  local st = HB.St("class")
  local all = AT.ClassChains()
  local data, nDone, nAll, open = {}, 0, 0, nil
  for i, ch in ipairs(all) do
    local a = AT.GetChain(ch)
    data[i] = a; a.ch = ch
    nDone, nAll = nDone + a.mineDone, nAll + a.mine
    local lv = Q.player.level or 1
    a.group = a.all and 3 or ch.min <= lv and 1 or 2
    -- (the one to look at first: one you're on, else the highest you can start)
    if a.group == 1 and (not open or a.mineDone > 0 and not a.all and open.mineDone == 0) then open = a end
  end
  top:Head(className(), L("Every quest only your class can do: %d of %d done.", nDone, nAll), HB.W - HB.NAV - 36)
  if #all == 0 then c:Text(0, 4, w, L["Your class has no quests of its own in ForeverDB."], 13, "dim", { wrap = true }); return 30, 1 end
  local cur
  for _, a in ipairs(data) do if a.ch.first == st.pick then cur = a end end
  cur = cur or open or data[1]
  local yy = 0
  if off then
    s:Card(0, yy, sw, 62, { line = "accent" })
    s:Text(12, yy + 8, sw - 24, L["Class quests are off in your route."], 12, "accent", { wrap = true, lines = 2 })
    s:Button(12, yy + 32, 0, 22, L["Turn them on"], function() Q.prefs.classQuests = true; QS.cache = {}; Q:Send("QC_PREFS_CHANGED"); Q.Planner:Build(); HB.Soon() end)
    yy = yy + 70
  end
  for g, name in ipairs({ L["For you now"], L["Later"], L["Done"] }) do
    local any
    for _, a in ipairs(data) do
      if a.group == g then
        if not any then any = true; s:Text(2, yy + 4, sw, name, 12, "accent"); yy = yy + 24 end
        -- (the one you picked shows what it brings; a second click folds that away)
        local unfold = a == cur and not st.fold
        local h = unfold and brings(s, yy + 46, sw, a) or 0
        a.y = yy
        if a == cur then st.y, st.h = yy, 44 + h end
        s:Card(0, yy, sw, 44 + h, { sel = unfold, under = true, fn = function()
          if a == cur then st.fold = not st.fold or nil else st.pick, st.fold = a.ch.first, nil; HB.canvasTop() end
          -- (the card stays under the mouse when the one above it folds, and what it shows is in sight)
          local at, from = a.y, s.scroll:GetVerticalScroll() or 0
          HB.Refresh()
          if st.y then
            local to, view = from + st.y - at, s.scroll:GetHeight() or 0
            if view > 0 and st.y + st.h > to + view then to = math.min(st.y, st.y + st.h - view) end
            s:ScrollTo(max(0, to))
          end
        end, line = a.all and GREEN or a == cur and "accent" or nil, tip = function()
          local t = { a.ch.title }
          t[#t + 1] = lessons(gives(a))
          t[#t + 1] = unfold and L["Click: hide what it brings"] or L["Click: what it brings"]
          return t
        end })
        s:Text(12, yy + 7, sw - 84, a.ch.title, 12, a.all and "good" or a == cur and "gold" or g == 2 and "dim" or "text")
        s:Text(sw - 9, yy + 7, 70, L("level %d", a.ch.min), 12, "dim", { right = true })
        s:Bar(12, yy + 28, sw - 84, a.total > 0 and a.done / a.total or 0, 5, a.all and "good" or "accent")
        s:Text(sw - 9, yy + 23, 60, a.done .. "/" .. a.total, 12, "dim", { right = true })
        yy = yy + 48 + h
      end
    end
  end
  local n = cur.next
  local btn, fn, on
  if not cur.all and n and cur.group == 1 then
    -- (the last quest carries the whole chain; one whose way there isn't open yet: the next step)
    local goal = cur.goal
    on = AT.Focused(cur.rows)
    btn = on and L["Stop"] or L["Lead me through it"]
    fn = function()
      if on then Q.Tracker:Focus(Q.char.focus); HB.Soon() else goQuest(goal, n, true) end
    end
  end
  local y = head(c, w, cur.ch.title, L("from level %d", cur.ch.min) .. "  -  " .. (cur.quests == 1 and L["1 quest"] or L("%d quests", cur.quests)), nil, cur.done, cur.total, btn, fn, on,
    L["The route does this whole chain first, from the step you're on to the last."])
  local hot, ask
  if not cur.all then y, ask = prep(c, y, w, cur.rows) end
  y, hot = HB.Tree(c, y, w, cur.rows, not cur.all and n or nil, { class = true })
  -- (what to get first is what you see first)
  jump(st, cur.ch.first, not ask and hot or nil)
  return y, yy
end, not Q.prefs.classQuests, ...) end })
Q:On("QC_READY", function()
  -- (your class' own picture)
  local cls = Q.player and Q.player.class
  if type(cls) == "string" and cls ~= "" then HB.BY.class.icon = ICONS .. "ClassIcon_" .. cls end
end)
-- (the game has sent a quest's rewards: what the chain teaches)
Q:On("QC_QUEST_LOADED", function() if HB.Shown("class") then HB.Soon(0.5) end end)
Q:Command("attune", "attunements and keys: what opens the raids and dungeons, step by step", function() HB.Flip2("attune") end)
Q:Command("class", "your class' own quests, chain by chain", function() HB.Flip2("class") end)
