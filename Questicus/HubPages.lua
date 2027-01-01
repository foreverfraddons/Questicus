-- The big window's pages, first half: Today, Route, Character, Gearing guide, Dungeons (Hub.lua has the window, Kit.lua the
-- drawing). What they show comes from the guides themselves: Today.lua, Planner.lua, GearGuide.lua, Dungeons.lua, Bosses.lua.
local Q = Questicus
local L = Q.L
local T = Q.T
local P = Q.Planner
local D = Q.Data
local QS = Q.Quests
local HB = Q.Hub
local GG = Q.GearGuide
local GL = Q.GearList
local GD = Q.Guide
local K = T.Kit
local floor, max, min, ceil = math.floor, math.max, math.min, math.ceil
local ICONS = "Interface\\Icons\\"
local GREEN = { 0.25, 1, 0.35 }

local GV = Q.GearLevel
local num = Q.Gear.Num
-- how much better, in points (user 2026-12-23: scores "instead of percentages")
local function gainText(g) return type(g) == "number" and num(g, true) or "" end
HB.GainText = gainText
function HB.Items(n) return n == 1 and L["1 item"] or L("%d items", n) end
-- ------------------------------------------------------------------ Today
HB.Page({ key = "today", title = "Today", icon = ICONS .. "INV_Misc_PocketWatch_01", draw = function(c, w)
  local TD = Q.Today
  local lv = Q.player.level or 1
  local y = c:Head(L["What would you like to do today?"], (TD.Level() or TD.On()) and L["Nothing is routed until you pick. You can change it any time."] or L["Your route goes on until you pick something else."], w)
  local cw, ch, n = floor((w - 8) / 2), 68, 0
  local ch0 = Q.char
  for _, e in ipairs(TD.CHOICES) do
    if lv >= (e.least or 0) then
      local busy = ch0.gmode or ch0.dmode or ch0.xmode or ch0.farm
      local on = e.key == "grind" and ch0.gmode or e.key == "dungeon" and ch0.dmode or e.key == "secrets" and ch0.xmode or ch0.farm and ch0.farm.kind == e.key
        or e.key == "quests" and not busy and (ch0.today == "quests" or lv < 60 and #(P.steps or {}) > 0)
      local x, yy = (n % 2) * (cw + 8), y + floor(n / 2) * (ch + 8)
      c:Card(x, yy, cw, ch, { sel = on and true or false, fn = function()
        -- (the route is on already: nothing to change, your own picks stay)
        if e.key == "quests" and lv < 60 then if not on or P.Paused() then TD.Normal() end else e.fn() end
        HB.Soon()
      end })
      c:Icon(x + 13, yy + 14, 40, e.icon, e.key ~= "quests" and (on and "accent" or true) or nil)
      c:Text(x + 66, yy + 15, cw - 80, L[e.title], 14, "gold")
      c:Text(x + 66, yy + 38, cw - 76, type(e.sub) == "function" and e.sub() or L[e.sub], 12, "dim")
      n = n + 1
    end
  end
  y = y + ceil(n / 2) * (ch + 8) + 4
  -- how far the endgame list is
  local pr = lv >= 60 and GG.Progress()
  if pr and #pr.parts > 0 then
    c:Card(0, y, w, 54, { fn = function() HB.Show("gear") end, tip = L["Click: the whole list"] })
    local parts = HB.Counted(pr)
    local pw = floor((w - 28 + 20) / #parts)
    for i, p in ipairs(parts) do
      local x = 14 + (i - 1) * pw
      c:Text(x, y + 13, pw - 66, L[p.strip or p.title], 12, "text")
      c:Text(x + pw - 20, y + 13, 44, L("%d of %d", p.done, p.total), 12, "dim", { right = true })
      c:Bar(x, y + 34, pw - 20, p.total > 0 and p.done / p.total or 0)
    end
    y = y + 62
  elseif lv < 60 and Q.Gear.SpecPicked() then
    y = y + HB.Gauge(c, 0, y, w, function() HB.Show("gear") end) + 8
  elseif not Q.Gear.SpecPicked() then
    c:Card(0, y, w, 46, { fn = function() HB.Show("gear") end })
    c:Text(14, y + 15, w - 28, lv < 60 and L["Pick your spec: the best gear for your level, slot by slot"] or L["Pick your spec and get your list: gear, enchants, quests and keys"], 13, "accent")
    y = y + 54
  end
  if HB.BlueStrip then y = HB.BlueStrip(c, y, w) end
  return y
end })

-- ------------------------------------------------------------------ Route
local function mapTiles(c, map, x0, y0, W, H)
  local ok, layers = pcall(C_Map.GetMapArtLayers, map)
  local lay = ok and layers and layers[1]
  local ok2, tex = pcall(C_Map.GetMapArtLayerTextures, map, 1)
  if not (lay and ok2 and tex and #tex > 0) then return false end
  local lw, lh, tw, th = lay.layerWidth or 1002, lay.layerHeight or 668, lay.tileWidth or 256, lay.tileHeight or 256
  local kx, ky = W / lw, H / lh
  local cols = ceil(lw / tw)
  -- (a piece, cut off where the map ends)
  local function piece(px, py, pw, ph, file, fw, fh, sub)
    local vw, vh = min(pw, lw - px), min(ph, lh - py)
    if vw <= 0 or vh <= 0 then return end
    c:Icon(x0 + px * kx, y0 + py * ky, vw * kx, file, nil, { h = vh * ky, sub = sub or -8, coord = { 0, vw / fw, 0, vh / fh } })
  end
  for i, f in ipairs(tex) do piece(((i - 1) % cols) * tw, floor((i - 1) / cols) * th, tw, th, f, tw, th) end
  -- what you've explored of it
  local X = C_MapExplorationInfo
  local ok3, seen = pcall(X and X.GetExploredMapTextures or function() end, map)
  for _, e in ipairs(ok3 and type(seen) == "table" and seen or {}) do
    if type(e.fileDataIDs) == "table" and (e.textureWidth or 0) > 0 then
      local wide, tall = ceil(e.textureWidth / tw), ceil(e.textureHeight / th)
      local function part(k, n, full, t)
        if k < n then return t, t end
        local px = full % t; if px == 0 then px = t end
        local f = 16; while f < px do f = f * 2 end
        return px, f
      end
      for r = 1, tall do
        local ph, fh = part(r, tall, e.textureHeight, th)
        for k = 1, wide do
          local pw, fw = part(k, wide, e.textureWidth, tw)
          local f = e.fileDataIDs[(r - 1) * wide + k]
          if f then piece(e.offsetX + (k - 1) * tw, e.offsetY + (r - 1) * th, pw, ph, f, fw, fh, -7) end
        end
      end
    end
  end
  return true
end
-- a spot on this very map (0-1), or nil
local function onMap(p, map)
  if not p then return nil end
  local m, x, y = D:MapPos(p)
  if m == map then return x, y end
  if not (p.i and p.x and C_Map and C_Map.GetMapPosFromWorldPos and CreateVector2D) then return nil end
  local ok, m2, pos = pcall(C_Map.GetMapPosFromWorldPos, p.i, CreateVector2D(p.x, p.y), map)
  if not ok or m2 ~= map or not pos then return nil end
  local px, py = pos.x, pos.y
  if pos.GetXY then px, py = pos:GetXY() end
  if px and px >= 0 and px <= 1 and py >= 0 and py <= 1 then return px, py end
end
-- soft: "band" (a thick one) or "thin": its sides fade over about a pixel - a plain one has stairs when it lies at an angle
-- (user 2026-12-24, the profession wheel: "edges of the circles look a little rough")
function K:Line(x1, y1, x2, y2, color, alpha, thick, soft)
  if not self.ink.CreateLine then return end
  if soft then
    local l = self:Take("line_" .. soft, function(c)
      local z = c.ink:CreateLine(nil, "ARTWORK", nil, 2)
      z:SetTexture(Q.MEDIA .. "line_" .. soft)
      if z.SetSnapToPixelGrid then z:SetSnapToPixelGrid(false); z:SetTexelSnappingBias(0) end
      return z
    end)
    local k = T.c[color] or color
    l:SetVertexColor(k[1], k[2], k[3], alpha or 1)
    -- (the picture has room for the fading sides: tools/draw_wheel.py)
    l:SetThickness((thick or 2) * (soft == "band" and 1.4 or 2))
    l:SetStartPoint("TOPLEFT", self.body, x1, -y1)
    l:SetEndPoint("TOPLEFT", self.body, x2, -y2)
    l:SetAlpha(1)
    return l
  end
  local l = self:Take("line", function(c) return c.ink:CreateLine(nil, "ARTWORK", nil, 2) end)
  local k = T.c[color] or color
  l:SetColorTexture(k[1], k[2], k[3], alpha or 1)
  l:SetThickness(thick or 2)
  l:SetStartPoint("TOPLEFT", self.body, x1, -y1)
  l:SetEndPoint("TOPLEFT", self.body, x2, -y2)
  l:SetAlpha(1)
  return l
end
HB.MapTiles, HB.OnMap = mapTiles, onMap
local function mapName(m)
  local i = m and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(m)
  return i and i.name or nil
end
HB.MapName = mapName
-- an entry of the step's own menu by its (translated) name
local function menuFn(index, name)
  for _, e in ipairs(GD.MenuItems(index)) do if e[1] == L[name] then return e[3], e[2] end end
end
HB.Page({ key = "route", title = "Route", icon = ICONS .. "INV_Misc_Map_01", draw = function(c, w)
  local st = HB.St("route")
  local steps = P.steps or {}
  local y = c:Head(L["Your route"], P.Paused() and L["Paused: EverArrow waits for what you pick."]
    or #steps > 0 and L("%d steps - about level %d by the end", #steps, P.endLevel or Q.player.level or 1) or L["Nothing is routed until you pick something."], w)
  if st.plan ~= steps then st.plan, st.sel = steps, 1 end        -- (a new route: the step you're on)
  local sel = min(st.sel or 1, max(1, #steps))
  if #steps == 0 then
    c:Button(0, y + 4, 0, 24, P.Paused() and L["Go on"] or L["What would you like to do today?"], function() if P.Paused() then P.SetPaused(false) else HB.Show("today") end end)
    return y + 40
  end
  local lw = 286
  local W = w - lw - 14
  local H = floor(W * 668 / 1002)
  local shown = min(#steps, st.all and #steps or 15)
  c:Card(0, y, lw, shown * 24 + 8)
  for i = 1, shown do
    local s = steps[i]
    local yy = y + 4 + (i - 1) * 24
    c:Card(2, yy, lw - 4, 24, { flat = i ~= sel, sel = i == sel, fn = function() st.sel = i; HB.Refresh() end, right = function(f) GD:Menu(i, f) end,
      tip = function()
        local t = { GD.StepText(s) }
        for _, l in ipairs(GD.ObjectiveLines(s)) do t[#t + 1] = l end
        t[#t + 1] = GD.PortTip(s, i)
        t[#t + 1] = Q.ClassNeeds.Tip(s) or Q.QuestNeeds.Tip(s)
        t[#t + 1] = L["Click: show it on the map. Right-click: more (remove, do next ...)"]
        return t
      end })
    local run = GD.DungeonOf(s) ~= nil
    c:Icon(9, yy + 4, 16, GD.StepIcon(s), nil, run and { color = { 0.85, 0.65, 1 } } or nil)
    c:Text(30, yy + 6, 22, i .. ".", 12, "dim")
    c:Text(52, yy + 6, lw - 62 - (i == 1 and 34 or 0), GD.StepText(s, true), 12, "text")
    if i == 1 then c:Text(lw - 8, yy + 6, 40, L["NOW"], 11, "accent", { right = true }) end
  end
  local by = y + shown * 24 + 16
  if #steps > shown then c:Button(0, by, 0, 22, L("Show all %d", #steps), function() st.all = true; HB.Refresh() end); by = by + 30 end
  -- the map of the step's zone: the way there and every step in the same zone
  local mx = lw + 14
  local pt = GD:Target(sel) or steps[sel].point
  local map = pt and D:MapPos(pt)
  local my = y
  c:Card(mx, my, W, H, { fill = "bg", fn = map and function()
    if WorldMapFrame then if not WorldMapFrame:IsShown() then ToggleWorldMap() end WorldMapFrame:SetMapID(map) end
  end or nil, tip = map and L["Click: the world map"] or nil })
  if map and mapTiles(c, map, mx, my, W, H) then
    local here = D:PlayerPos()
    local lx, ly = onMap(here, map)
    if lx then lx, ly = mx + lx * W, my + ly * H end
    local px, py = lx, ly
    local pins = {}
    for i, s in ipairs(steps) do
      if i > 30 then break end
      local p = i == sel and pt or i == 1 and GD:Target(1) or s.point
      local a, b = onMap(p, map)
      if a then
        a, b = mx + a * W, my + b * H
        if px then c:Line(px, py, a, b, i == 1 and { 0.22, 0.9, 0.82 } or { 1, 1, 1 }, i == 1 and 1 or 0.55, i == 1 and 3 or 2, "thin") end
        px, py = a, b
        -- (steps on top of each other: the first of them, or the one you clicked)
        local near
        for k, q in ipairs(pins) do if (q[1] - a) ^ 2 + (q[2] - b) ^ 2 < 14 * 14 then near = k end end
        if not near then pins[#pins + 1] = { a, b, i } elseif i == sel then pins[near] = { a, b, i } end
      else px, py = nil, nil end
    end
    for k = #pins, 1, -1 do
      local a, b, i = pins[k][1], pins[k][2], pins[k][3]
      local s = i == sel and 24 or 20
      local col = i == sel and T.c.accent or { 0.85, 0.79, 0.65 }
      c:Icon(a - s / 2, b - s / 2, s, Q.MEDIA .. "dot", nil, { color = col, sub = 3 })
      c:Icon(a - s / 2 + 2, b - s / 2 + 2, s - 4, Q.MEDIA .. "dot", nil, { color = { 0.09, 0.07, 0.05 }, sub = 4 })
      c:Text(a - 15, b - 6, 30, tostring(i), 11, "text", { center = true })
    end
    if lx then c:Icon(lx - 8, ly - 8, 16, "Interface\\Minimap\\MinimapArrow", nil, { sub = 5 }) end
    c:Text(mx + 9, my + H - 20, W - 18, mapName(map) or "", 12, "text")
  else
    c:Text(mx + 14, my + 14, W - 28, L["No map for this step: EverArrow shows the way."], 13, "dim", { wrap = true })
  end
  my = my + H + 8
  -- the step you clicked: what to do with it
  local x = mx
  local next_, nt = menuFn(sel, "Do this next")
  local rem, rt = menuFn(sel, "Remove from route")
  local later, lt = menuFn(sel, "Skip for now")
  if next_ and sel > 1 then x = x + c:Button(x, my, 0, 22, L["Do this next"], next_, { tip = nt }) + 6 end
  if later then x = x + c:Button(x, my, 0, 22, L["Later"], later, { tip = lt }) + 6 end
  if rem then x = x + c:Button(x, my, 0, 22, L["Remove"], rem, { tip = rt }) + 6 end
  c:Text(x + 4, my + 4, mx + W - x - 4, L["Click a step to see it on the map. EverArrow leads you to step 1."], 12, "dim")
  my = my + 32
  -- EyeKneed's shopping list
  local E = _G.EyeKneed
  local shop = E and E.Shop and E.Shop.List and E.Shop.List()
  local open = {}
  for _, e in ipairs(type(shop) == "table" and shop or {}) do
    if type(e) == "table" and e.item and (e.got or 0) < (e.want or 1) then open[#open + 1] = e end
  end
  if #open > 0 then
    local toggle = E.Shop.Toggle and function() pcall(E.Shop.Toggle) end or nil
    c:Card(mx, my, W, 70, { under = true, fn = toggle, tip = L["Click: EyeKneed's shopping list"] })
    c:Text(mx + 12, my + 9, W - 24, L["EyeKneed: still to get"], 12, "accent")
    local n = min(3, #open)
    for i = 1, n do
      local e, ix = open[i], mx + 12 + (i - 1) * floor((W - 24) / n)
      local name, icon = K.ItemLook(e.item)
      c:Card(ix - 4, my + 27, floor((W - 24) / n) - 2, 38, { flat = true, item = e.item, fn = toggle, tip = L["Click: EyeKneed's shopping list"] })
      c:Icon(ix, my + 31, 28, icon, true)
      c:Text(ix + 36, my + 31, floor((W - 24) / n) - 44, name, 12, "text")
      c:Text(ix + 36, my + 47, floor((W - 24) / n) - 44, L("%d of %d", e.got or 0, e.want or 1), 12, "dim")
    end
    my = my + 78
  end
  return max(my, by)
end })

-- ------------------------------------------------------------------ the gear pages' shared pieces
-- what a click on "get it" does, in a word: by where the item comes from
local function getWord(id)
  local FM = Q.Farm
  if FM and FM.COST[id] then return L["Farm Reals"] end
  local r = GG.Item(id)
  for _, s in ipairs(r and r.src or {}) do
    if GG.Mine(s) then
      if s[1] == "r" or s[1] == "v" then
        local fac, stand = FM.RepOf(id)
        if fac and FM.ToGo(fac, stand) > 0 then return L["Farm rep"] end
        return L["Lead me"]
      elseif s[1] == "c" then if not GG.LeftOut(s[2], s.own, id) then return GG.CraftWord(s) end
      elseif s[1] == "d" then
        if (s[3] or 0) > 0 and D:Dungeon(s[3]) then return L["Dungeon"] end
        -- (somebody out in the world; a drop from anywhere: the auction house)
        return (s[2] or 0) > 0 and L["Lead me"] or (s[3] or 0) > 0 and L["Dungeon"] or L["Buy"]
      elseif s[1] == "s" or s[1] == "p" or s[1] == "q" and (Q.Quests:Info(s[2]) or GG.GiverOf(s[2])) then return L["Lead me"] end
    end
  end
  -- (nowhere to go that anybody knows of: no button that does nothing)
end
HB.GetWord = getWord
-- something to wear that you have already: "bags" or "bank"
local function ownIt(id)
  local eq = C_Item and C_Item.IsEquippableItem or IsEquippableItem
  if eq then local ok, v = pcall(eq, id); if ok and v == false then return nil end elseif not GG.Item(id) then return nil end
  return GV.InBags(id) and "bags" or not Q.Gear.IsWornID(id) and GG.Have(id) and "bank" or nil
end
local function haveWord(id, own)
  if own == "bags" then return L["Put it on"] elseif own == "bank" then return L["in your bank"] end
  return getWord(id)
end
-- the same for an option of the lists by level
function HB.OptionWord(x)
  local own = GV.Own(x)
  if own == "bags" then return L["Put it on"] elseif own == "bank" then return L["in your bank"] end
  if x.kind == "a" then return L["Buy"] elseif x.kind == "d" then return L["Dungeon"] elseif x.kind == "c" then local s = GG.CraftSource(x.id); return s and GG.CraftWord(s) or L["Materials"]
  elseif x.kind == "v" or x.kind == "p" then return getWord(x.id) end
  return L["Lead me"]
end
function HB.OptionTip(x)
  local lv = Q.player.level or 1
  local sf = GV.SuffixText(x)
  local t = { L("Score %s, %s against what you wear", num(x.score), num(x.gain, true)), (GV.Where(x)), x.need > lv and L("From level %d", x.need) or L("For level %d and up", x.need),
    false }
  if sf then
    -- (every enchantment it can have, best first; what was up for sale at the last scan with its price)
    local l, up = GV.Suffixes(x)
    t[#t + 1] = "|cffffd100" .. L["Its enchantment is random. The best for you first:"] .. "|r"
    local function line(o, i)
      local nm = GV.SuffixName(x.id, o.id)
      t[#t + 1] = (o.text == sf and "|cff1eff00" or "|cffffffff") .. i .. ". " .. (nm and nm .. ": " or "") .. o.text .. "|r  -  " .. L("score %s", num(o.score))
        .. (o.price and "  -  |cffffd100" .. L("for sale: %s", Q.ProfGuide.Coin(o.price)) .. "|r" or "")
    end
    -- (the first five, the one it's listed with and the best one that was up)
    local priced
    for i = 1, #l do
      if i <= 5 or l[i].text == sf or not priced and l[i].price then line(l[i], i) end
      priced = priced or l[i].price
    end
    if up == false then t[#t + 1] = L["None of them was for sale at the last auction house scan."] end
  end
  if x.pair then t[#t + 1] = L("Together with: %s", (K.ItemLook(x.pair))) end
  local more = {}
  for _, k in ipairs(GV.KINDS) do if x.kinds[k] and k ~= x.kind then more[#more + 1] = L[GV.KIND_NAME[k]] end end
  t[#t + 1] = #more > 0 and L("Also: %s", table.concat(more, ", ")) or false
  t[#t + 1] = L["Click: lead me to it. Right-click: why it's better. Shift-click: link it."]
  return t
end
-- puts on what's in your bags; false: not now (a fight, an old client)
function HB.Wear(id, slot)
  local put = C_Item and C_Item.EquipItemByName or EquipItemByName
  if not put or InCombatLockdown and InCombatLockdown() then return false end
  return (pcall(put, id, slot))
end
-- a wide row for an item: icon, name, where from, how much better, a button
local function press(id, X)
  if X and X.worn then return end
  if X and GV.Own(X) == "bags" or not X and ownIt(id) == "bags" then
    if not HB.Wear(X and X.suffix and GV.BagLink(id, X.suffix) or id, X and X.inv) then HB.Say(L["Not in combat."]) end
    HB.Soon(0.5) return
  end
  HB.Go(id, X); HB.Soon()
end
HB.Press = press
function HB.ItemRow(c, x, y, w, id, o)
  o = o or {}
  local name, icon, col, there = K.ItemLook(id)
  if not there then HB.loading = true end
  -- (o.x: an option of the lists by level, scored already)
  local X = o.x
  local sf = X and GV.SuffixText(X)
  if X and X.suffix then name = GV.FullName(X, name) end     -- (one that is too small to give stats still has its name)
  local g, _, _, pts
  if X then g, pts = X.worn and "worn" or X.gain > 0 and X.gain or false, X.score else g, _, _, pts = GG.Gain(id) end
  local go = function() press(id, X) end
  local role = GG.Role()                                -- (kept: a PvP page's rows go on asking with the PvP weights)
  if g == nil then HB.loading = true end
  local top = o.h or 46
  local h = top + (sf and 15 or 0)
  local link = X and GV.SuffixLink(id, X.suffix) or nil
  c:Card(x, y, w, h, { sel = o.sel, item = id, link = link, fn = o.fn or go, right = function() if Q.GearWhy then Q.GearWhy:Show(link or id, role) end end,
    tip = X and function() return HB.OptionTip(X) end or { GG.Where(id) or false, o.star and L["* = class guides or simulator sets pick it for this role too"] or false, L["Right-click: why it's better. Shift-click: link it."] } })
  local tx = x + 10
  if o.n then c:Text(tx, y + floor(h / 2) - 7, 16, tostring(o.n), 12, "dim"); tx = tx + 18 end
  c:Icon(tx, y + floor(h / 2) - 16, 32, icon, col)
  tx = tx + 42
  local right = x + w - 8
  local word = X and HB.OptionWord(X) or not X and haveWord(id, ownIt(id)) or nil
  if not o.plain and g ~= "worn" and word then right = right - c:Button(right, y + floor(h / 2) - 12, o.bw or 0, 24, word, go, { right = true }) - 8 end
  local val = g == "worn" and L["you wear it"] or g == nil and "..." or type(g) == "number" and gainText(g) or ""
  c:Text(right, y + floor(h / 2) - (pts and 15 or 7), g == "worn" and 100 or 56, val, 12, GREEN, { right = true })
  if pts then c:Text(right, y + floor(h / 2) + 2, 100, L("score %s", num(pts)), 12, "dim", { right = true }) end
  right = right - ((g == "worn" or pts) and 92 or 60)
  -- (the random enchantment's stats under the name, then where from)
  local ty = y + floor(top / 2) - 15
  c:Text(tx, ty, right - tx, name .. (o.star and "  |cffffd100*|r" or ""), 13, col)
  if sf then ty = ty + 15; c:Text(tx, ty + 1, right - tx, sf, 12, GREEN) end
  c:Text(tx, ty + 17, right - tx, o.sub or GG.WhereShort(id), 12, "dim")
  return h
end
-- which spec? asked where the page needs one; returns true while it's asking
function HB.AskSpec(c, w, y)
  if Q.Gear.SpecPicked() and not GG.picking then return nil end
  local _, h = c:Text(0, y, w, L["Which spec do you play? Gear, enchants and stat weights are all worked out for it. You can change it here at any time."], 13, "dim", { wrap = true })
  y = y + h + 12
  for _, key in ipairs(Q.Gear.ROLES[Q.player.class] or {}) do
    local mine = Q.prefs.role == key
    c:Card(0, y, w, 50, { sel = mine, fn = function() GG.role, GG.picking = nil, nil; Q.Gear.PickSpec(key); GG.Stale(); HB.Refresh() end })
    c:Icon(12, y + 9, 32, ICONS .. "INV_Misc_Book_11", true)
    c:Text(56, y + 9, w - 180, L[Q.Gear.RoleName(key)], 14, "gold")
    c:Text(56, y + 28, w - 180, L("Best stats on gear: %s.", GG.CountsText(key)), 12, "dim")
    if mine then c:Text(w - 14, y + 18, 120, L["your spec"], 12, "good", { right = true }) end
    y = y + 56
  end
  return y
end
-- the parts of the endgame list that count towards being ready for raids
function HB.Counted(pr)
  local out = {}
  for _, p in ipairs(pr.parts) do if not p.extra then out[#out + 1] = p end end
  return out
end
local function specName() return L[Q.Gear.RoleName(GG.Role())] end

-- ------------------------------------------------------------------ Character
local GEAR_ICON = { head = "INV_Helmet_08", neck = "INV_Jewelry_Necklace_01", shoulder = "INV_Shoulder_02", back = "INV_Misc_Cape_01", chest = "INV_Chest_Plate16", wrist = "INV_Bracer_16",
  hands = "INV_Gauntlets_10", waist = "INV_Belt_09", legs = "INV_Pants_03", feet = "INV_Boots_07", finger = "INV_Jewelry_Ring_19", trinket = "INV_Misc_Rune_01",
  onehand = "INV_Sword_04", offhand = "INV_Misc_Flower_04", twohand = "INV_Hammer_04", ranged = "INV_Weapon_Bow_02", relic = "INV_Relics_TotemofRage" }
local LEFT = { "head", "neck", "shoulder", "back", "chest", "wrist", "main", "off", "ranged" }
local RIGHT = { "hands", "waist", "legs", "feet", "finger", "finger", "trinket", "trinket" }
HB.Page({ key = "char", title = "Character", icon = ICONS .. "INV_Misc_Head_Orc_01", enter = function()
  GG.picking = nil
  HB.St("char").task = nil
  if HB.extras and HB.extras.model then HB.extras.model.__up = nil end
end, draw = function(c, w)
  local st = HB.St("char")
  if st.tab == "talents" and not GG.picking then return Q.TalentPage.Draw(c, w, st) end
  if GG.picking or not Q.Gear.SpecPicked() then
    local y = c:Head(L["Your character"], "", w)
    return HB.AskSpec(c, w, y)
  end
  local low = GV.On()                                   -- (before 60: what you wear, and your best options for the slot you pick)
  c:Text(0, 2, w - 380, L("%s gear", specName()), 18, "accent")
  Q.TalentPage.Tabs(c, w, st)
  local y = 38
  GG.Hold(true)
  local rows, loading
  if low then
    rows = {}
    for _, e in ipairs({ { "head", 1 }, { "neck", 2 }, { "shoulder", 3 }, { "back", 15 }, { "chest", 5 }, { "wrist", 9 }, { "onehand", 16 }, { "offhand", 17 }, { "ranged", 18 },
      { "hands", 10 }, { "waist", 6 }, { "legs", 7 }, { "feet", 8 }, { "finger", 11 }, { "finger", 12 }, { "trinket", 13 }, { "trinket", 14 } }) do
      local wid, link = GG.WornAt(e[2])
      -- (a slot nothing goes in at your level or for your class isn't there)
      local from = GL.FROM[Q.player.class] or {}
      local k = (e[1] == "onehand" or e[1] == "offhand") and "weapon" or e[1]
      if wid or (from[k] or 99) <= (Q.player.level or 1) + 5 then rows[#rows + 1] = { slot = e[1], id = wid, done = wid ~= nil, none = wid == nil, link = link, inv = e[2] } end
    end
  else rows, loading = GG.GearGoals(GG.Role(), "pre") end
  if loading then HB.loading = true end
  local by = {}
  for _, r in ipairs(rows) do
    local s = (r.slot == "onehand" or r.slot == "twohand") and "main" or r.slot == "offhand" and "off" or r.slot == "relic" and "ranged" or r.slot
    if s == "main" and by.main then s = "off" end                -- (a weapon in each hand)
    by[s] = by[s] or {}
    table.insert(by[s], r)
  end
  local SH, colW = 44, 172
  local detW = low and 266 or 210
  local midX, midW = colW + 6, w - 2 * (colW + 6) - detW - 12
  local first
  local function slot(name, k, x, yy, rev)
    local r = by[name] and by[name][k]
    if not r then return end
    local key = name .. k
    local id = r.id
    if not id then
      local on = st.sel == key
      c:Card(x, yy, colW, SH - 2, { flat = not on, sel = on, fn = function() st.sel = key; HB.Refresh() end, tip = { L[GG.SLOT_NAMES[r.slot]], L["Nothing worn there yet"], low and L["Click: your best options for it"] or false } })
      c:Icon(rev and x + colW - 38 or x + 4, yy + 4, 34, ICONS .. GEAR_ICON[r.slot], true, { grey = true, alpha = 0.35 })
      c:Text(rev and x + colW - 46 or x + 46, yy + 13, colW - 52, L[GG.SLOT_NAMES[r.slot]], 12, "dim", { right = rev })
      return on and r or nil
    end
    if not r.done and not r.pending and (not first or first.done or (r.gain or 0) > (first.gain or 0)) or r.better and (not first or first.done and (r.gain or 0) > (first.gain or 0)) then first = r; first.key = key end
    local on = st.sel == key
    c:Card(x, yy, colW, SH - 2, { flat = not on, sel = on, item = id, fn = function() st.sel = key; HB.Refresh() end, right = function() if id and Q.GearWhy then Q.GearWhy:Show(id, GG.Role()) end end })
    local nm, icon, col, there = K.ItemLook(id)
    if not there then HB.loading = true end
    local ix = rev and x + colW - 38 or x + 4
    c:Icon(ix, yy + 4, 34, icon, col, r.done and { alpha = 1 } or nil)
    if r.done and not low then c:Icon(ix + 22, yy + 24, 14, "Interface\\RaidFrame\\ReadyCheck-Ready") end
    local tx, tw = rev and x + colW - 46 or x + 46, colW - 52
    c:Text(tx, yy + 5, tw, nm, 12, col, { right = rev })
    c:Text(tx, yy + 22, tw, low and (name == "main" and L["Main hand"] or L[GG.SLOT_NAMES[r.slot]]) or r.better and L["fine for raids"] or r.done and L["you have it"] or r.pending and "..." or r.have and L["in your bags"] or (r.gain or 0) >= 0.05 and gainText(r.gain) or L["on the list"], 12, r.done and "dim" or GREEN, { right = rev })
    return key == st.sel and r or nil
  end
  local pick
  local seen = {}
  for i, n in ipairs(LEFT) do seen[n] = (seen[n] or 0) + 1; pick = slot(n, seen[n], 0, y + (i - 1) * SH, false) or pick end
  for i, n in ipairs(RIGHT) do seen[n] = (seen[n] or 0) + 1; pick = slot(n, seen[n], midX + midW + 6, y + (i - 1) * SH, true) or pick end
  if not pick and first then st.sel = nil; pick = first end
  if low and not pick then st.sel = nil end
  -- you, with the chosen piece on
  local mh = 9 * SH - 2
  c:Card(midX, y, midW, mh, { fill = "bg" })
  local id = pick and pick.id
  local first1                                          -- (low: the best option, tried on)
  local lowSlots = low and pick and (pick.slot == "onehand" and { "onehand", "twohand" } or { pick.slot })
  local lowList = lowSlots and HB.OptionList(lowSlots)
  if lowList then
    for _, x in ipairs(lowList) do if not x.worn and x.gain > 0 then first1 = x.id; break end end
  end
  local m = HB.Extra("model", function(cv)
    local f = CreateFrame("DressUpModel", nil, cv.body)
    f:SetFrameLevel(cv.lv + 5)
    f:EnableMouse(false)
    -- (some clients drop the model with its frame: dressed again the next time it shows)
    f.__gone, f.__up, f.__want = false, false, false
    f:SetScript("OnHide", function(s) s.__gone = (GetTime and GetTime()) or 0 end)
    f:SetScript("OnShow", function(s) if s.__gone and ((GetTime and GetTime()) or 0) > s.__gone then s.__up = nil end s.__gone = false end)
    return f
  end)
  m:ClearAllPoints()
  m:SetPoint("TOPLEFT", c.body, "TOPLEFT", midX + 2, -y - 2)
  m:SetSize(midW - 4, mh - 4)
  local worn = { tostring(first1 or id or 0) }
  for s = 1, 19 do local ok, l = pcall(GetInventoryItemID or function() end, "player", s); worn[s + 1] = ok and not Q.Secret(l) and tostring(l or 0) or "0" end
  local want = table.concat(worn, ":")
  if m.__want ~= want or not m.__up then
    m.__want, m.__up = want, true
    pcall(m.SetUnit, m, "player")
    local try = first1 or id and not pick.done and id
    if try and m.TryOn then pcall(m.TryOn, m, "item:" .. try) end
  end
  -- what it is and how to get it
  local dx = w - detW
  local lowH = 0
  if low and not pick then
    -- nothing picked: the better gear your route brings you
    c:Card(dx, y, detW, mh)
    c:Text(dx + 12, y + 12, detW - 24, L["Upgrades on your route"], 13, "accent")
    local yy, n = y + 38, 0
    for i, s in ipairs(P.steps or {}) do
      local u = s.upgrade
      if u and n < 5 then
        n = n + 1
        local nm, icon, q, there = K.ItemLook(u.item)
        if not there then HB.loading = true end
        c:Card(dx + 5, yy, detW - 10, 42, { flat = true, item = u.item, fn = function() HB.St("route").plan, HB.St("route").sel = P.steps, i; HB.Show("route") end, tip = { L("Step %d", i) .. ": " .. GD.StepText(s) } })
        c:Icon(dx + 12, yy + 5, 30, icon, q)
        c:Text(dx + 50, yy + 5, detW - 60, nm, 12, q)
        c:Text(dx + 50, yy + 22, detW - 60, gainText(u.gain) .. "  " .. L("Step %d", i), 12, GREEN)
        yy = yy + 44
      end
    end
    if n == 0 then local _, h = c:Text(dx + 12, yy, detW - 24, L["Nothing better on it right now."], 12, "dim", { wrap = true }); yy = yy + h + 8 end
    local _, hh = c:Text(dx + 12, yy + 6, detW - 24, L["Click a slot: your best options for it, from quests, dungeons, crafting, vendors and the auction house."], 12, "text", { wrap = true })
    HB.AuctionNote(c, dx + 12, yy + hh + 16, detW - 24)
  elseif low then
    lowH = HB.OptionPanel(c, dx, y, detW, lowSlots, pick, mh, function() st.sel = nil; HB.Refresh() end)
  elseif pick then
    local nm, icon, col = K.ItemLook(id)
    c:Card(dx, y, detW, mh)
    -- (the picked piece itself: its tooltip, as on every other item here - user 2026-12-23)
    if id then c:Card(dx + 6, y + 6, detW - 12, 50, { flat = true, item = id, right = function() if Q.GearWhy then Q.GearWhy:Show(id, GG.Role()) end end }) end
    c:Icon(dx + 12, y + 12, 36, icon, col)
    c:Text(dx + 58, y + 13, detW - 68, nm, 14, col, { wrap = true, lines = 2 })
    local yy = y + 60
    local function para(t, color)
      if not t or t == "" then return end
      local _, h = c:Text(dx + 12, yy, detW - 24, t, 12, color, { wrap = true, lines = 5 })
      yy = yy + h + 8
    end
    para(L[GG.SLOT_NAMES[pick.slot]], "dim")
    if pick.better then
      para(L["Good enough for raids: one of the top choices for this slot."], "good")
      para(L("Better in the finished outfit: %s", (K.ItemLook(pick.better))) .. "  " .. gainText(pick.gain or 0), "gold")
      if pick.pair then para(L("Together with: %s", (K.ItemLook(pick.pair))), "text") end
      para(GG.Where(pick.better), "text")
      local own = ownIt(pick.better)
      local word = haveWord(pick.better, own)
      if word then c:Button(dx + 12, yy, detW - 24, 26, word, function() if own ~= "bags" then HB.Go(pick.better) elseif not HB.Wear(pick.better, pick.inv) then HB.Say(L["Not in combat."]) end HB.Soon(0.5) end); yy = yy + 32 end
      c:Button(dx + 12, yy, detW - 24, 26, L["Why is it better?"], function() Q.GearWhy:Show(pick.better, GG.Role()) end); yy = yy + 38
    elseif pick.done then para(L["As good as the list, or on it"], "good")
    elseif pick.empty then para(L["Nothing worn there yet"], GREEN)
    elseif pick.plan then
      -- (planned as part of the whole outfit: what it's worth there, and what it does if you put it on today)
      para(L("%s points in the finished outfit", num(pick.gain, true)), GREEN)
      if pick.now and math.abs(pick.now - pick.gain) >= 0.5 then
        para(pick.now > 0 and L("%s points if you put it on now", num(pick.now, true)) or L("%s points if you put it on now - wait for the rest", num(pick.now, true)), pick.now > 0 and GREEN or "gold")
      end
    elseif pick.gain then para(L("%s points better than what you wear", num(pick.gain, true)), GREEN) end
    -- the set it belongs to: how many you wear, and how many the finished outfit has
    local sid = Q.GearSets.Of(id)
    if sid then
      local n = 0
      for s = 1, 18 do local wid = GG.WornAt(s); if wid and Q.GearSets.Of(wid) == sid then n = n + 1 end end
      local pl = GG.Outfit()
      para(L("%s: you wear %d, the finished outfit has %d", Q.GearSets.Name(sid), n, pl and pl.sets[sid] or n), "text")
    end
    if not pick.done then
      if pick.pair then para(L("Together with: %s", (K.ItemLook(pick.pair))), "text") end
      para(GG.Where(id), "text")
      local own = ownIt(id)
      local word = haveWord(id, own)
      if word then c:Button(dx + 12, yy, detW - 24, 26, word, function() if own ~= "bags" then HB.Go(id) elseif not HB.Wear(id, pick.inv) then HB.Say(L["Not in combat."]) end HB.Soon(0.5) end); yy = yy + 32 end
      c:Button(dx + 12, yy, detW - 24, 26, L["Why is it better?"], function() Q.GearWhy:Show(id, GG.Role()) end); yy = yy + 38
    end
    -- the next best ones for this slot
    local n = 0
    for _, e in ipairs(GG.List(GG.Role(), pick.slot, "pre")) do
      if e[1] ~= id and e[1] ~= pick.better and n < 3 and not GG.Skip(e[1]) then
        local g = GG.Gain(e[1])
        if g == nil then HB.loading = true end
        if type(g) == "number" and yy < y + mh - 40 then
          if n == 0 then c:Rect(dx + 12, yy, detW - 24, 1, "line"); c:Text(dx + 12, yy + 9, detW - 24, (pick.plan or pick.better) and L["Also better right now"] or L["Next best"], 12, "accent"); yy = yy + 30 end
          n = n + 1
          local a, b, q = K.ItemLook(e[1])
          c:Card(dx + 6, yy - 3, detW - 12, 28, { flat = true, item = e[1], fn = function() HB.Go(e[1]); HB.Soon() end, tip = { GG.Where(e[1]) } })
          c:Icon(dx + 12, yy, 22, b, q)
          c:Text(dx + 42, yy + 5, detW - 98, a, 12, q)
          c:Text(dx + detW - 12, yy + 5, 44, gainText(g), 12, "text", { right = true })
          yy = yy + 30
        end
      end
    end
  end
  GG.Hold(false)
  if low then
    -- (how well geared you are, under your slots)
    local gh = HB.Gauge(c, 0, y + 9 * SH + 6, w - detW - 12, function() HB.Show("gear") end)
    y = y + max(9 * SH + 6 + gh, lowH) + 8
  else y = y + 9 * SH + 8 end
  if not low then y = y + HB.AuctionNote(c, 0, y, w); y = y + HB.BudgetBar(c, 0, y, w) end
  if not low then y = y + HB.Targets(c, 0, y, w) end
  local pr = not low and GG.Progress()
  if pr and #pr.parts > 0 then
    c:Card(0, y, w, 48)
    local parts = HB.Counted(pr)
    local pw = floor((w - 28 + 20) / #parts)
    for i, p in ipairs(parts) do
      local x = 14 + (i - 1) * pw
      c:Text(x, y + 11, pw - 66, L[p.strip or p.title], 12, "text")
      c:Text(x + pw - 20, y + 11, 44, L("%d of %d", p.done, p.total), 12, "dim", { right = true })
      c:Bar(x, y + 31, pw - 20, p.total > 0 and p.done / p.total or 0)
    end
    y = y + 56
  end
  return y
end })

-- ------------------------------------------------------------------ Gearing guide
local TABS = { { "plan", "To do" }, { "pre", "Before raids" }, { "raid", "Raids" }, { "pvp", "PvP" }, { "ench", "Enchants" } }
-- a line of the endgame list with its tick: enchants, quests and keys, professions
local function goalLine(c, x, y, w, key, g)
  local text, val, fn, tip
  if key == "ench" then
    local e = g.on or g.list[1]
    text = L[GG.ENCH_NAMES[g.slot]] .. ": " .. GG.EnchantName(e)
    val = g.none and L["nothing worn there"] or not g.done and g.other and L["another one is on it"] or nil
    tip = { GG.EnchantName(e), GG.EnchantWhere(e) }
    for k = 2, #g.list do tip[#tip + 1] = L("As good: %s", GG.EnchantName(g.list[k])) end
    if not g.done then tip[#tip + 1] = L["Click: lead me to it, or put what it takes on EyeKneed's shopping list"]; fn = function() GG.GoEnchant(g.list[1]) end end
  elseif key == "quests" or key == "access" then
    text = L[g.step.title]
    val = (g.state == "log" or g.state == "started" or g.begun) and L["started"] or nil
    tip = { L[g.step.title], L[g.step.text] }
    fn = function() GG.GoStep(g); HB.Soon() end
  else
    text = L[Q.ProfGuide.NAME[g.line]]
    val = g.skill .. " / 300"
    fn = function() HB.Show("prof", g.line) end
  end
  if g.done then val = L["done"]; fn = nil end
  c:Card(x, y - 2, w, 22, { flat = true, fn = fn, tip = tip })
  c:Tick(x + 6, y + 2, g.done)
  c:Text(x + 26, y + 2, w - 36 - (val and 84 or 0), text, 12, g.done and "dim" or "text")
  if val then c:Text(x + w - 6, y + 2, 82, val, 12, g.done and "good" or "dim", { right = true }) end
  return 22
end
local function partCard(c, x, y, w, parts)
  local h = 14
  for _, p in ipairs(parts) do h = h + 38 + #p.rows * 22 + (p.extra and 18 or 0) end
  c:Card(x, y, w, h)
  local yy = y + 12
  for _, p in ipairs(parts) do
    c:Text(x + 12, yy, w - 90, L[p.title], 13, "accent")
    c:Text(x + w - 12, yy, 70, L("%d of %d", p.done, p.total), 12, "text", { right = true })
    c:Bar(x + 12, yy + 19, w - 24, p.total > 0 and p.done / p.total or 0)
    yy = yy + 31
    if p.extra then c:Text(x + 12, yy, w - 24, L["Good to have, not needed for raids"], 12, "dim"); yy = yy + 18 end
    for _, want in ipairs({ false, true }) do
      for _, g in ipairs(p.rows) do if (g.done == true) == want then yy = yy + goalLine(c, x + 6, yy, w - 12, p.key, g) end end
    end
    yy = yy + 7
  end
  return h
end
-- what your gear has to reach at 60: hit, expertise, Defense, a healer's mana. Returns the height taken
function HB.Targets(c, x, y, w)
  local role = GG.Role()
  local l = Q.Gear.Targets(role)
  if not l or #l == 0 then return 0 end
  local NAME = { HIT = "Hit", EXP = "Expertise", DEF = "Defense", MANA = "Mana for a 5-minute fight" }
  local pw = floor((w - 28 + 20) / #l)
  c:Card(x, y, w, 48)
  for i, t in ipairs(l) do
    local tx = x + 14 + (i - 1) * pw
    local ok = t.have >= t.goal - 0.05
    local f = t.pct and "%g%%" or "%g"
    local have = f:format(floor(t.have * 10 + 0.5) / 10)
    c:Card(tx - 6, y + 4, pw - 8, 40, { flat = true, tip = { L[NAME[t.key]], L[Q.Gear.TARGET_TIP[t.key]] } })
    c:Text(tx, y + 11, pw - 116, L[NAME[t.key]], 12, "text")
    c:Text(tx + pw - 20, y + 11, 94, L("%s of %s", have, f:format(t.goal)), 12, ok and "good" or "dim", { right = true })
    c:Bar(tx, y + 31, pw - 20, t.goal > 0 and min(1, max(0, t.have / t.goal)) or 1)
  end
  return 56
end
-- the stats a spec wants, as bars
local function statsCard(c, x, y, w)
  local pvp = GG.view == "pvp"
  local role = GG.Role()
  local wt = Q.Gear:Weights(role)
  local l, top = {}, 0
  for k, v in pairs(wt) do if type(v) == "number" and v > 0 and Q.Gear.STAT_NAMES[k] and not Q.Gear.PCT[k] then l[#l + 1] = { k, v }; top = max(top, v) end end
  table.sort(l, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
  -- (weapon damage a second counts far more a point than anything: the bars go by the best other stat)
  if l[1] and l[2] and l[1][2] > 3 * l[2][2] then top = l[2][2] end
  local n = min(7, #l)
  c:Card(x, y, w, 42 + n * 20 + 34)
  c:Text(x + 12, y + 11, w - 24, pvp and L("What %s wants in PvP", specName()) or L("What %s wants", specName()), 13, "accent")
  local yy = y + 36
  for i = 1, n do
    c:Text(x + 12, yy, w - 116, L[Q.Gear.STAT_NAMES[l[i][1]]], 12, "text")
    c:Bar(x + w - 100, yy + 5, 54, min(1, l[i][2] / top))
    c:Text(x + w - 10, yy, 32, ("%.2f"):format(l[i][2]):gsub("0$", ""), 12, "text", { right = true })
    yy = yy + 20
  end
  c:Button(x + 12, yy + 4, w - 24, 22, L["Change weights"], function() Q:ShowOptions("Stat weights") end)
  return 42 + n * 20 + 34
end
local function dungeonCard(c, x, y, w)
  local dl, l2
  if GV.On() and not HB.St("gear").sixty then dl, l2 = GV.Dungeons(5) else dl, l2 = GG.Dungeons(5) end
  if l2 then HB.loading = true end
  if #dl == 0 then return 0 end
  c:Card(x, y, w, 40 + #dl * 34)
  c:Text(x + 12, y + 11, w - 24, L["Dungeons with most for you"], 13, "accent")
  for i, d in ipairs(dl) do
    local yy = y + 34 + (i - 1) * 34
    local dn = D:Dungeon(d.area)
    c:Card(x + 4, yy, w - 8, 32, { flat = true, fn = function() HB.Show("dungeons", { area = d.area }) end, tip = function()
      local t = { GG.AreaName(d.area) or "?" }
      for _, id in ipairs(d.items) do t[#t + 1] = GG.Name(id) .. " - " .. GG.Where(id) end
      return t
    end })
    c:Icon(x + 12, yy + 3, 26, (Q.Dungeons.Art(dn and dn[1])), true)
    c:Text(x + 46, yy + 10, w - 104, GG.AreaName(d.area) or "?", 12, "text")
    c:Text(x + w - 12, yy + 10, 54, HB.Items(#d.items), 12, "accent", { right = true })
  end
  return 40 + #dl * 34
end
HB.StatsCard, HB.DungeonCard, HB.GEAR_ICON = statsCard, dungeonCard, GEAR_ICON
HB.Page({ key = "gear", title = "Gearing guide", icon = ICONS .. "INV_Chest_Plate16", 
  enter = function() GG.picking = nil end, draw = function(c, w)
  local st = HB.St("gear")
  if GG.picking or not Q.Gear.SpecPicked() then
    return HB.AskSpec(c, w, c:Head(L["Gearing guide"], "", w))
  end
  if GV.On() and not st.sixty then return HB.LevelGear(c, w, st) end
  local tab = st.tab or "plan"
  local tabs = {}
  if GV.On() then tabs[1] = { L("Back to level %d", Q.player.level or 1), function() st.sixty = nil; HB.canvasTop(); HB.Refresh() end } end
  for _, t in ipairs(TABS) do tabs[#tabs + 1] = { L[t[2]], function() st.tab, st.slot = t[1], nil; HB.canvasTop(); HB.Refresh() end, tab == t[1] } end
  tabs[#tabs + 1] = { L["Change spec"], function() GG.picking = true; HB.Refresh() end, false, L["The spec everything here is for - click to pick another."] }
  local x0 = c:Tabs(w, 0, tabs)
  c:Text(0, 2, x0 - 10, L["Gearing guide"] .. ": " .. specName(), 18, "accent")
  local y = 38
  local role = GG.Role()
  if tab ~= "ench" then y = y + HB.AuctionNote(c, 0, y - 4, w); if tab ~= "raid" then y = y + HB.BudgetBar(c, 0, y, w, true) end end
  if tab == "plan" then
    local e = GG.Endgame()
    if e.loading then HB.loading = true end
    c:Card(0, y, w, 50, { tip = { L["Ready for raids"], L["Counts gear before raids, enchants and Onyxia's attunement. An item among the top 5 choices for its slot counts, even if there is better."] } })
    c:Text(14, y + 12, 80, e.pct .. "%", 22, "accent")
    c:Text(92, y + 9, 300, L["Ready for raids"], 13, "text")
    c:Text(w - 14, y + 9, 220, L("%d of %d things done", e.done, e.total), 12, "dim", { right = true })
    c:Bar(92, y + 30, w - 106, e.total > 0 and e.done / e.total or 0, 7)
    y = y + 60
    GG.Hold(true)
    local lw = w - 282 - 12
    local yy = y
    c:Text(0, yy, lw, L["Biggest upgrades you can get now"], 13, "accent"); yy = yy + 22
    local list, l1, spent = GG.Next(8)
    yy = yy + HB.SpentLine(c, 0, yy, lw, spent)
    Q.GearBudget.Sort(list, function(x) return Q.GearBudget.CostID(x.id), x.gain end)
    if l1 then HB.loading = true end
    for i, x in ipairs(list) do yy = yy + HB.ItemRow(c, 0, yy, lw, x.id, { star = x.star, sel = i == 1, sub = L[GG.SLOT_NAMES[x.slot]] .. "  -  " .. GG.Where(x.id) }) + 6 end
    if #list == 0 then
      local _, h = c:Text(0, yy, lw, l1 and L["Loading items..."] or L["Nothing on the list beats what you wear - time for raids."], 13, "dim", { wrap = true }); yy = yy + h + 10
    end
    yy = yy + 4
    yy = yy + dungeonCard(c, 0, yy, lw) + 8
    GG.Hold(false)
    local ry = y
    local side = {}
    for _, p in ipairs(e.parts) do if p.key == "ench" or p.key == "access" or p.key == "quests" or p.key == "prof" then side[#side + 1] = p end end
    ry = ry + partCard(c, w - 282, ry, 282, side) + 8
    local cap = Q.GearWeights.HitCap(Q.player.class, role, 60)
    if cap > 0 then
      local _, h = c:Text(w - 282, ry, 282, L("Against raid bosses hit from gear counts in full up to %d%%; get it from the pieces you'd wear anyway.", cap), 12, "dim", { wrap = true })
      ry = ry + h
    end
    return max(yy, ry)
  elseif tab == "ench" then
    -- (raids and PvP want different ones - user 2026-12-23)
    local pvp = st.enchPvp == true
    local rows = GG.EnchantGoals(pvp and role .. "@pvp" or role)
    local x1 = c:Tabs(w, y - 4, { { L["Dungeons and raids"], function() st.enchPvp = nil; HB.Refresh() end, not pvp }, { L["PvP"], function() st.enchPvp = true; HB.Refresh() end, pvp } })
    local _, eh = c:Text(0, y, x1 - 10, pvp and L["For PvP: health and Stamina first, speed on the boots. Shown for what you hold now."] or L["The best enchant for each slot, for what you hold now."], 12, "dim", { wrap = true })
    y = y + max(28, eh + 8)
    for _, g in ipairs(rows) do
      local e = g.on or g.list[1]
      c:Card(0, y, w, 46, { sel = false, fn = not g.done and function() GG.GoEnchant(g.list[1]) end or nil })
      c:Icon(12, y + 7, 32, ICONS .. (GEAR_ICON[g.slot] or "INV_Misc_Gem_01"), true)
      c:Text(56, y + 8, 110, L[GG.ENCH_NAMES[g.slot]], 12, "dim")
      c:Text(170, y + 8, w - 330, GG.EnchantName(e), 13, "gold")
      c:Text(170, y + 25, w - 330, g.done and "" or GG.EnchantWhere(e), 12, "dim")
      if g.done then c:Tick(w - 30, y + 16, true, 16)
      else c:Button(w - 10, y + 11, 0, 24, e[3] > 0 and L["Buy"] or L["Materials"], function() GG.GoEnchant(g.list[1]) end, { right = true }) end
      y = y + 52
    end
    return y
  end
  return GG.AsPvP(tab == "pvp", HB.GearLists, c, w, y, st, tab)
end })
-- the lists, slot by slot
function HB.GearLists(c, w, y, st, tab)
  local role = GG.Role()
  GG.Hold(true)
  local avail = {}
  for _, s in ipairs(GG.SLOTS) do if #GG.List(role, s, tab) > 0 then avail[#avail + 1] = s end end
  local cur = st.slot
  if not cur or #GG.List(role, cur, tab) == 0 then cur = avail[1] end
  local yy = y
  for _, s in ipairs(avail) do
    local best, done = nil, false
    for _, e in ipairs(GG.List(role, s, tab)) do
      local g = GG.Gain(e[1])
      if g == "worn" then done = true elseif type(g) == "number" and not GG.Skip(e[1]) and (not best or g > best) then best = g end
    end
    c:Card(0, yy, 172, 27, { flat = s ~= cur, sel = s == cur, fn = function() st.slot = s; HB.canvasTop(); HB.Refresh() end })
    c:Icon(5, yy + 3, 20, ICONS .. GEAR_ICON[s], true)
    c:Text(34, yy + 7, 88, L[GG.SLOT_NAMES[s]], 12, "text")
    if best then c:Text(166, yy + 7, 46, gainText(best), 12, GREEN, { right = true })
    elseif done then c:Tick(150, yy + 6, true, 14) end
    yy = yy + 29
  end
  local mx, rw = 184, (tab == "pre" or tab == "pvp") and 206 or 0
  local mw = w - mx - (rw > 0 and rw + 12 or 0)
  local my = y
  if cur then
    local INV = { head = 1, neck = 2, shoulder = 3, back = 15, chest = 5, wrist = 9, hands = 10, waist = 6, legs = 7, feet = 8, finger = 11, trinket = 13, onehand = 16, offhand = 17, twohand = 16, ranged = 18, relic = 18 }
    local worn = GG.WornAt(INV[cur])
    -- (the icon of the pages before 60, as a switch: these lists have no sources to pick from)
    if tab == "pre" then
      c:Switch(mx + mw - 32, my - 1, GG.PvPOn(), function() GG.SetPvP(not GG.PvPOn()); HB.Refresh() end)
      c:Text(mx + mw - 38, my, 90, L["PvP"], 12, "dim", { right = true })
    end
    c:Text(mx, my, tab == "pre" and mw - 110 or mw, L[GG.SLOT_NAMES[cur]] .. ". " .. (worn and L("You wear: %s", (K.ItemLook(worn))) or L["Nothing worn there yet"]), 12, "dim"); my = my + 22
    local i, left, dear = 0, 0, 0
    local all = {}
    for n, e in ipairs(GG.List(role, cur, tab)) do all[n] = e end
    for _, e in ipairs(Q.GearBudget.Sort(all, function(e) return Q.GearBudget.CostID(e[1]), (GG.Gain(e[1])) end)) do
      if GG.OwnCraft(e[1]) then left = left + 1
      elseif GG.Skip(e[1]) then dear = dear + 1
      else i = i + 1; my = my + HB.ItemRow(c, mx, my, mw, e[1], { n = i, star = e[2], sel = i == 1 }) + 6 end
    end
    my = my + HB.DearLine(c, mx, my, mw, dear)
    if left > 0 then
      local _, lh = c:Text(mx, my, mw, GG.LeftText(left), 12, "dim", { wrap = true })
      my = my + lh + 8
    end
  end
  local _, nh = c:Text(mx, my + 2, mw, tab == "raid" and L["What the open raids drop: Barrow Deeps (10 players), Hyjal Summit (20) and Onyxia's Lair (40)."]
    or tab == "pvp" and GG.PvpText(role) or L["Best first for your spec. * = class guides or simulator sets pick it too."], 12, "dim", { wrap = true })
  my = my + nh + 8
  local ry = y
  if rw > 0 then
    ry = ry + statsCard(c, w - rw, ry, rw) + 8
    if tab == "pre" then ry = ry + dungeonCard(c, w - rw, ry, rw) end
  end
  GG.Hold(false)
  return max(yy, my, ry)
end
function HB.canvasTop() local cv = HB.Canvas(); if cv then cv.scroll:SetVerticalScroll(0) end end

-- ------------------------------------------------------------------ Dungeons
-- the upgrades before raids that drop in dungeons: [area] = { list = { id ... }, npc = { [npc] = { id ... } } }
local function upgrades()
  local out, loading = {}, false
  if not Q.Gear.SpecPicked() then return out, false end
  local role = GG.Role()
  if GV.On() then
    -- (before 60: what is for your level, or a little above it)
    local lv = Q.player.level or 1
    for _, slot in ipairs(GG.SLOTS) do
      local l, ld = {}, false
      if slot ~= "relic" then l, ld = GV.Options(slot, GV.Floor(lv), min(59, lv + 5), { d = true }, role) end
      loading = loading or ld
      for _, x in ipairs(l) do
        if x.gain > 0.05 and not x.worn then
          for _, s in ipairs(GV.Item(x.id).src) do
            if s[1] == "d" and (s[3] or 0) > 0 and D:Dungeon(s[3]) then
              local r = out[s[3]]
              if not r then r = { list = {}, npc = {}, seen = {} }; out[s[3]] = r end
              if not r.seen[x.id] then r.seen[x.id] = true; r.list[#r.list + 1] = x.id end
              -- (a weapon for either hand comes by twice)
              local b = s[2] or 0
              r.npc[b] = r.npc[b] or {}
              if not r.seen[b .. ":" .. x.id] then r.seen[b .. ":" .. x.id] = true; table.insert(r.npc[b], x.id) end
            end
          end
        end
      end
    end
    return out, loading
  end
  for _, slot in ipairs(GG.SLOTS) do
    for _, e in ipairs(GG.List(role, slot, "pre")) do
      local src = GG.Item(e[1]).src
      for _, s in ipairs(src) do
        if s[1] == "d" and (s[3] or 0) > 0 then
          local g = GG.Gain(e[1])
          if g == nil then loading = true end
          if type(g) == "number" then
            local r = out[s[3]]
            if not r then r = { list = {}, npc = {}, seen = {} }; out[s[3]] = r end
            if not r.seen[e[1]] then r.seen[e[1]] = true; r.list[#r.list + 1] = e[1] end
            local n = s[2] or 0
            r.npc[n] = r.npc[n] or {}
            table.insert(r.npc[n], e[1])
          end
        end
      end
    end
  end
  return out, loading
end
local function dgPic(e)
  local pic = Q.Dungeons.Art(e.name)
  if pic ~= Q.Dungeons.CASTLE then return pic end
  local tiles = Q.Dungeons.DrawnMap(e.name, e.area)
  return tiles and tiles[6] or Q.Dungeons.ZoneTile(e.area) or pic
end
HB.DungeonPic = dgPic
local function FMName(npc) local n = D.db.npc[npc]; return n and n[1] or Q.Farm.BossName(npc) end
-- (WoW: Forever's own dungeons: the bosses people have reported, not every elite in there)
local function bossesOf(e)
  if not Q.Dungeons.BossNames(e) then
    -- (all of its parts: Blackrock Spire has two)
    local out, seen = {}, {}
    for _, d in ipairs(Q.Farm.DUNGEONS) do
      if d.area == e.area then
        for _, npc in ipairs(d.bosses) do if not seen[npc] then seen[npc] = true; out[#out + 1] = { name = FMName(npc), nid = npc } end end
      end
    end
    if out[1] then return out end
  end
  return Q.Bosses:List(e)
end
-- what of it drops in this very wing (the others share the area)
-- (returns how many, and the ones no boss of its list drops - a wing leaves those out: nobody says whose they are)
local function wingUps(r, e)
  if not r then return 0, {} end
  local n, seen, rest = 0, {}, {}
  for _, b in ipairs(bossesOf(e)) do
    for _, id in ipairs(b.nid and r.npc[b.nid] or {}) do if not seen[id] then seen[id] = true; n = n + 1 end end
  end
  if not e.wing then for _, id in ipairs(r.list) do if not seen[id] then rest[#rest + 1] = id; n = n + 1 end end end
  return n, rest
end
local function sameDg(a, b) return a and b and a.area == b.area and a.wing == b.wing end
-- one boss: everything he drops, the fight, your runs (user 2026-12-23: "build the whole boss breakdown, quests items recipes etc etc into the big
-- display window so its not a seperate pop out")
local function lootBox(c, x, y, w, title, list, note, sub)
  c:Text(x + 11, y + 9, w - 130, title, 13, "accent")
  if note then c:Text(x + w - 11, y + 10, 118, note, 12, "dim", { right = true }) end
  local yy = y + 30
  for _, it in ipairs(list) do
    local name, icon, q, there = K.ItemLook(it.id)
    if not there then HB.loading = true end
    c:Rect(x + 6, yy, w - 12, 1, "line", 0.5)
    c:Card(x + 3, yy + 1, w - 6, 38, { flat = true, item = it.id, fn = function() if Q.GearWhy then Q.GearWhy:Show(it.id, GG.Role()) end end,
      tip = it.cat == "boss" and { L["Click: why it's better, stat by stat"] } or nil })
    c:Icon(x + 11, yy + 6, 28, icon, q)
    local g = (it.cat == "boss" or it.cat == "world") and GG.Gain(it.id) or nil
    local tw = w - 48 - (type(g) == "number" and g > 0 and 104 or g == "worn" and 104 or 58)
    c:Text(x + 48, yy + 5, tw, name, 12, q)
    c:Text(x + 48, yy + 21, tw, sub and sub(it) or Q.Bosses.ItemSub(it.id), 11, "dim")
    if type(g) == "number" and g > 0 then c:Text(x + w - 56, yy + 13, 50, gainText(g), 12, GREEN, { right = true })
    elseif g == "worn" then c:Text(x + w - 56, yy + 13, 50, L["worn"], 12, "dim", { right = true }) end
    c:Text(x + w - 11, yy + 13, 44, Q.Bosses.Percent(it.chance), 12, "text", { right = true })
    yy = yy + 40
  end
  c:Card(x, y, w, yy - y + 3, { under = true })
  return yy + 11
end
local function bossPage(c, w, y, e, b, ups)
  local BT, RW, RG, R, st = Q.Bosses, Q.RunWindow, Q.RunGuide, Q.Runs, HB.St("dungeons")
  local lw = 236
  local yy = y
  for _, x in ipairs(BT:List(e)) do
    local dead = BT:Killed(e.area, x.name)
    local on = x.name == b.name
    c:Card(0, yy, lw, 46, { sel = on, fn = function() st.boss = x.name; HB.canvasTop(); HB.Refresh() end })
    c:Face(8, yy + 6, 34, x, { dead = dead, ring = on and "accent" or "line", back = "bg2" })
    c:Text(52, yy + 8, lw - 60, BT:Name(x), 12, dead and "dim" or on and "gold" or "text")
    local n = ups and x.nid and ups.npc[x.nid] and #ups.npc[x.nid] or 0
    c:Text(52, yy + 25, lw - 60, n == 1 and L["1 upgrade"] or n > 1 and L("%d upgrades", n) or x.extra and L["not in every run"] or "", 12, n > 0 and GREEN or "dim")
    yy = yy + 50
  end
  local x, cw = lw + 12, w - lw - 12
  local ry = y
  c:Card(x, ry, cw, 82)
  c:Face(x + 13, ry + 13, 56, b, { ring = "gold", back = "bg2" })
  c:Text(x + 84, ry + 20, cw - 250, BT:Name(b), 17, "gold")
  c:Text(x + 84, ry + 44, cw - 250, BT:Rank(b), 12, "dim")
  local cur = R:Current()
  if cur and cur.area == e.area and not cur.ended then
    local dead = BT:Killed(e.area, b.name)
    c:Button(x + cw - 12, ry + 14, 140, 24, dead and L["Not killed"] or L["Mark as killed"], function() BT:SetKilled(e.area, b.name, not dead); HB.Soon(0.05) end, { right = true })
  end
  if Q.Author and Q.Author:IsAuthor() then c:Button(x + cw - 12, ry + 44, 140, 24, L["Edit fight notes"], function() Q.Author:Edit("boss:" .. b.name:lower(), b.name .. " - fight notes") end, { right = true }) end
  ry = ry + 90
  if b.spec then
    local chk = RG.Check(b.spec)
    if chk.state ~= "no" then
      local h = RW.Condition(c, x, ry, cw, { b = b, chk = chk, state = chk.state == "missing" and "missing" or "todo" }, true)
      if h > 0 then ry = ry + h + 8 end
    end
    if b.spec.tip then
      local _, h = c:Text(x + 4, ry, cw - 8, L[b.spec.tip], 12, "dim", { wrap = true })
      ry = ry + h + 10
    end
  end
  local cat = { boss = {}, quest = {}, recipe = {}, world = {} }
  for _, it in ipairs(BT:Loot(b)) do table.insert(cat[it.cat], it) end
  -- (what is better for you and below blue: it's there too)
  local has = {}
  for _, it in ipairs(cat.boss) do has[it.id] = true end
  for _, id in ipairs(ups and b.nid and ups.npc[b.nid] or {}) do
    if not has[id] then
      for k, it in ipairs(cat.world) do if it.id == id then table.remove(cat.world, k); break end end
      local ch
      for _, d in ipairs(BT.NpcDrops(b.nid)) do if d[1] == id then ch = d[2] end end
      table.insert(cat.boss, 1, { id = id, chance = ch, cat = "boss" })
    end
  end
  while #cat.world > 12 do table.remove(cat.world) end
  -- (recipes that drop all over the world and hardly ever here: left out)
  for k = #cat.recipe, 1, -1 do if (cat.recipe[k].chance or 0) < 0.002 then table.remove(cat.recipe, k) end end
  local a = floor((cw - 12) * 0.56)
  local x2, w2 = x + a + 12, cw - a - 12
  local ly = ry
  if #cat.boss > 0 then ly = lootBox(c, x, ly, a, L["Loot"], cat.boss, L["better for you"])
  else c:Text(x + 4, ly + 4, a - 8, L["No loot known yet."], 12, "dim"); ly = ly + 28 end
  if #cat.quest > 0 then
    ly = lootBox(c, x, ly, a, #cat.quest == 1 and L["Quest item"] or L["Quest items"], cat.quest, nil, function(it)
      return it.quest and (it.part and L("A part of what %s needs", RW.Title(it.quest)) or L("For %s", RW.Title(it.quest))) or BT.ItemSub(it.id)
    end)
  end
  if #cat.world > 0 then ly = lootBox(c, x, ly, a, L["World drops"], cat.world) end
  -- the fight
  local lines = BT:Fight(b)
  c:Text(x2 + 11, ry + 9, w2 - 22, L["The fight"], 13, "accent")
  local _, h = c:Text(x2 + 11, ry + 31, w2 - 22, #lines > 0 and table.concat(lines, "\n") or L["No fight notes yet."], 12, "dim", { wrap = true })
  c:Card(x2, ry, w2, h + 42, { under = true })
  ry = ry + h + 50
  if #cat.recipe > 0 then ry = lootBox(c, x2, ry, w2, L["Recipes"], cat.recipe) end
  -- your runs of it
  local mine, best = {}, nil
  for _, r in ipairs(R.store()) do
    if r.area == e.area and (r.wing or false) == (e.wing or false) then
      if #mine < 4 then mine[#mine + 1] = r end
      if r.done and (not best or r.done < best) then best = r.done end
    end
  end
  if #mine > 0 then
    c:Text(x2 + 11, ry + 9, w2 - 120, L["Your runs"], 13, "accent")
    if best then c:Text(x2 + w2 - 11, ry + 10, 110, L("best %s", R.Clock(best)), 12, "dim", { right = true }) end
    local by = ry + 31
    for _, r in ipairs(mine) do
      c:Card(x2 + 3, by, w2 - 6, 20, { flat = true, fn = function() R:ShowRun(r) end, tip = { date and r.start and date("%Y-%m-%d %H:%M", r.start) or "?", L["Click: its bosses and loot"] } })
      c:Text(x2 + 11, by + 3, 60, date and r.start and date("%m-%d", r.start) or "", 12, "dim")
      c:Text(x2 + 62, by + 3, 60, r.done and R.Clock(r.done) or "-", 12, "text")
      c:Text(x2 + 118, by + 3, 70, R.Money(R.Earned(r)), 12, "gold")
      c:Text(x2 + w2 - 11, by + 3, w2 - 200, (BreakUpLargeNumbers and BreakUpLargeNumbers(r.xp or 0) or tostring(r.xp or 0)) .. " " .. L["XP"], 12, "text", { right = true })
      by = by + 20
    end
    c:Card(x2, ry, w2, by - ry + 6, { under = true })
    ry = by + 14
  end
  return max(yy, ly, ry)
end
-- before you go in: what to bring, which quests to have, who is called in there
local function before(c, x, y, w, e, bosses)
  local RG, RW, DG = Q.RunGuide, Q.RunWindow, Q.Dungeons
  local cols = {}
  local take, seen, call, have = {}, {}, {}, 0
  for _, b in ipairs(bosses) do
    local spec = b.spec
    local chk = spec and RG.Check(spec)
    if chk and chk.state ~= "no" then
      local nm = Q.Bosses:Name(b)
      for _, n in ipairs(chk.needs) do
        -- (one that is found in there is nothing to bring)
        local from = spec.need and n.need.k
        if seen[n.id] then seen[n.id].t = seen[n.id].t .. ", " .. nm
        elseif not from or n.ok then
          local r = RW.Need(n)
          local t = { icon = r.icon, q = r.q, name = r.name, t = nm, ok = n.ok, say = r.ok and r.have or L["nobody has it"], item = n.id, from = r.from, bring = true }
          seen[n.id] = t; take[#take + 1] = t
        end
      end
      if spec.call and #chk.needs == 0 and not spec.quest then call[#call + 1] = { face = b, name = nm, t = L[spec.call], blue = true } end
    end
  end
  local qs, n = {}, 0
  for _, id in ipairs(e.quests) do
    local s = DG:QuestState(id, Q.player.level or 1)
    if s == "log" or s == "can" then
      n = n + 1
      if s == "log" then have = have + 1 end
      local i = QS:Info(id)
      qs[#qs + 1] = { icon = s == "log" and "Interface\\GossipFrame\\ActiveQuestIcon" or "Interface\\GossipFrame\\AvailableQuestIcon", plain = true, name = i and i.title or "?", ok = s == "log",
        say = s ~= "log" and L["pick it up"] or "", quest = s == "can" and id or nil, t = i and i.givers and i.givers[1] and D:Name(i.givers[1]) or "" }
    end
  end
  table.sort(qs, function(a, b) if a.ok ~= b.ok then return not a.ok end return a.name < b.name end)
  if #take > 0 then cols[#cols + 1] = { L["Bring with you"], "", take } end
  if #qs > 0 then cols[#cols + 1] = { L["Quests first"], L("%d of %d", have, n), qs } end
  if #call > 0 then cols[#cols + 1] = { L["Called inside"], "", call } end
  if #take == 0 and #call == 0 then return y end
  c:Text(x + 2, y, w, L["Before you go in"], 13, "accent"); y = y + 22
  local gap = 8
  local cw = floor((w - gap * (#cols - 1)) / #cols)
  local bottom = y
  for i, col in ipairs(cols) do
    local cx = x + (i - 1) * (cw + gap)
    local nw = col[2] ~= "" and 56 or 0
    c:Text(cx + 9, y + 8, cw - nw - 20, col[1], 12, "gold")
    if nw > 0 then c:Text(cx + cw - 9, y + 8, nw, col[2], 11, "dim", { right = true }) end
    local yy = y + 28
    for k = 1, min(#col[3], 5) do
      local r = col[3][k]
      c:Rect(cx + 6, yy, cw - 12, 1, "line", 0.5)
      c:Card(cx + 3, yy + 1, cw - 6, 36, { flat = true, item = r.item, tip = { not r.item and r.name or r.from or false, r.t, r.quest and L["Click: the route goes there first"] or nil },
        fn = r.quest and function() GG.Focus(r.quest); HB.Soon() end or r.face and function() Q.Bosses:ShowBoss(e, r.face) end or nil })
      if r.face then c:Face(cx + 9, yy + 6, 26, r.face, { back = "bg2", ring = "line" })
      elseif r.plain then c:Icon(cx + 12, yy + 10, 17, r.icon)
      else c:Icon(cx + 9, yy + 6, 26, r.icon, r.q) end
      if not r.blue then c:Icon(cx + cw - 22, yy + 12, 13, r.ok and "Interface\\RaidFrame\\ReadyCheck-Ready" or "Interface\\RaidFrame\\ReadyCheck-NotReady") end
      local tw = cw - 42 - (r.blue and 8 or 26)
      c:Text(cx + 41, yy + 5, tw, r.name, 12, "text")
      c:Text(cx + 41, yy + 20, tw, (r.say and r.say ~= "" and r.say .. ". " or "") .. r.t, 11, "dim")
      yy = yy + 37
    end
    if #col[3] > 5 then c:Text(cx + 9, yy + 4, cw - 18, L("and %d more", #col[3] - 5), 11, "dim"); yy = yy + 20 end
    c.beforeCards = c.beforeCards or {}
    c.beforeCards[i] = { cx, cw }
    bottom = max(bottom, yy + 4)
  end
  for i = 1, #cols do c:Card(c.beforeCards[i][1], y, c.beforeCards[i][2], bottom - y, { under = true }) end
  return bottom + 12
end
HB.Page({ key = "dungeons", title = "Dungeons", icon = Q.MEDIA .. "p_portal", enter = function(e)
  local st = HB.St("dungeons")
  if e == "runs" then st.tab, st.boss, st.runArea = "runs", nil, nil
  elseif type(e) == "table" and e.runs then st.tab, st.boss = "runs", nil
  elseif type(e) == "table" then
    st.boss = e.boss
    st.pick = { area = e.area, wing = e.wing }; if st.tab == "runs" then st.tab = nil end; st.jump = true end
end, draw = function(c, w)
  local DG, st = Q.Dungeons, HB.St("dungeons")
  local tab = st.tab or "you"
  local function to(t) return function() st.tab = t; HB.canvasTop(); HB.Refresh() end end
  local one = st.boss and st.pick and DG.EntryOf(st.pick.area, st.pick.wing) or nil
  local boss
  for _, b in ipairs(one and Q.Bosses:List(one) or {}) do if b.name == st.boss then boss = b end end
  if not boss then st.boss = nil end
  if boss then
    c:Tabs(w, 0, { { L["All dungeons"], function() st.boss = nil; HB.canvasTop(); HB.Refresh() end }, { L["Lead me there"], function() HB.LeadTo(one.area, DG.Title(one)) end } })
  else c:Tabs(w, 0, { { L["For you"], to("you"), tab == "you" }, { L["All"], to("all"), tab == "all" }, { L["Your runs"], to("runs"), tab == "runs" } }) end
  c:Text(0, 2, w - 280, boss and DG.Title(one) or L["Dungeons"], 18, "accent")
  local y = 38
  if tab == "runs" and not st.boss then return HB.RunsPage(c, w, y) end
  local lv = Q.player.level or 1
  GG.Hold(true)
  local ups, loading = upgrades()
  if loading then HB.loading = true end
  if boss then
    local h = bossPage(c, w, y, one, boss, ups[one.area])
    GG.Hold(false)
    return h
  end
  local list = {}
  for i, e in ipairs(DG:List()) do
    local open, inlog = 0, 0
    for _, id in ipairs(e.quests) do
      if QS.log[id] then inlog = inlog + 1; open = open + 1 elseif not QS.done[id] and QS:Available(id) then open = open + 1 end
    end
    local u = wingUps(ups[e.area], e)
    local fits = e.lo and lv >= e.lo - 1 and (lv <= (e.hi or e.lo) + 3 or u > 0)
    if tab == "all" or fits and (u > 0 or open > 0 or lv <= (e.hi or e.lo) + 1) or tab == "you" and DG.ModeIs(e) or st.jump and st.pick and e.area == st.pick.area and (st.pick.wing == nil or e.wing == st.pick.wing) then
      list[#list + 1] = { e = e, u = u, open = open, i = i }
    end
  end
  if tab == "you" then
    table.sort(list, function(a, b)
      local x, z = a.u * 2 + a.open, b.u * 2 + b.open
      if x ~= z then return x > z end
      return a.i < b.i
    end)
  end
  local cur
  for _, r in ipairs(list) do if sameDg(r.e, st.pick) then cur = r end end
  -- (an area without its wing: the first of its wings)
  if not cur and st.pick then for _, r in ipairs(list) do if not cur and r.e.area == st.pick.area then cur = r end end end
  cur = cur or list[1]
  if not cur then
    GG.Hold(false)
    local _, h = c:Text(0, y, w, L["No dungeon for your level yet. \"All\" shows every one of them."], 13, "dim", { wrap = true })
    return y + h
  end
  local lw = 252
  local yy = y
  for _, r in ipairs(list) do
    local e = r.e
    c:Card(0, yy, lw, 46, { sel = r == cur, fn = function() st.pick = { area = e.area, wing = e.wing }; HB.Refresh() end })
    c:Icon(7, yy + 6, 34, dgPic(e), true)
    c:Text(50, yy + 8, lw - 108, DG.Title(e), 12, DG.ModeIs(e) and "gold" or "text")
    c:Text(lw - 9, yy + 8, 50, e.lo and (e.lo == (e.hi or e.lo) and tostring(e.lo) or e.lo .. "-" .. e.hi) or "?", 12, "dim", { right = true })
    local t = {}
    if r.u > 0 then t[1] = r.u == 1 and L["1 upgrade"] or L("%d upgrades", r.u) end
    if r.open > 0 then t[#t + 1] = r.open == 1 and L["1 quest"] or L("%d quests", r.open) end
    c:Text(50, yy + 25, lw - 60, #t > 0 and table.concat(t, ", ") or L["nothing left for you"], 12, #t > 0 and "accent" or "dim")
    yy = yy + 50
  end
  -- the one you picked
  local e, dx, dw = cur.e, lw + 12, w - lw - 12
  local BT = Q.Bosses
  local ry = y
  c:Card(dx, ry, dw, 82)
  c:Icon(dx + 13, ry + 13, 56, dgPic(e), true)
  c:Text(dx + 84, ry + 12, dw - 230, DG.Title(e), 17, "gold")
  local time_, runs = DG:ClearTime(e)
  local gold = DG:GoldPerRun(e)
  local bits = {}
  if e.lo then bits[1] = L("Level %s", e.lo == (e.hi or e.lo) and e.lo or e.lo .. "-" .. e.hi) end
  if time_ then bits[#bits + 1] = (runs or 0) > 0 and L("%d min, your runs", max(1, floor(time_ / 60 + 0.5))) or L("about %d min", max(1, floor(time_ / 60 + 0.5))) end
  if gold then bits[#bits + 1] = L("about %s a run", DG.MoneyText(gold)) end
  c:Text(dx + 84, ry + 35, dw - 230, table.concat(bits, ", "), 12, "dim")
  local mode = DG.ModeIs(e)
  c:Text(dx + 84, ry + 53, dw - 230, mode and L["Dungeon mode is on: the route gets its quests, then takes you there"] or L["Get all quests: the route picks them up first, then goes in"], 12, mode and "good" or "dim")
  c:Button(dx + dw - 12, ry + 14, 130, 24, L["Lead me there"], function() HB.LeadTo(e.area, DG.Title(e)) end, { right = true })
  c:Button(dx + dw - 12, ry + 44, 130, 24, mode and L["Stop dungeon mode"] or L["Get all quests"], function() P:DungeonMode(not mode and e.area or nil, not mode and e.wing or nil); HB.Soon() end, { right = true, sel = mode })
  ry = ry + 90
  local u = ups[e.area]
  local bosses = bossesOf(e)
  local today = {}
  for _, d in ipairs(Q.Farm.DUNGEONS) do if d.area == e.area then for _, npc in ipairs(d.bosses) do today[npc] = Q.Farm.Today().done[npc] and true or nil end end end
  ry = before(c, dx, ry, dw, e, bosses)
  local _, rest = wingUps(u, e)
  local none = #bosses == 0
  if none then c:Text(dx, ry, dw, L["Its bosses aren't known yet: they're written down when you fight them."], 12, "dim", { wrap = true }); ry = ry + 26 end
  if not none or #rest > 0 then
    -- (a boss's upgrades beside him, two a line)
    local lines = {}
    for i, b in ipairs(bosses) do
      local items = u and b.nid and u.npc[b.nid] or {}
      lines[i] = max(1, ceil(#items / 2))
    end
    local total = 0
    for _, n in ipairs(lines) do total = total + n * 24 end
    local boxH = total + ceil(#rest / 2) * 24
    c:Card(dx, ry, dw, boxH + 8)
    local by = ry + 4
    local iw = floor((dw - 206 - 8) / 2)
    local function drops(list, top)
      for k, id in ipairs(list) do
        local ix, iy = dx + 206 + ((k - 1) % 2) * iw, top + floor((k - 1) / 2) * 24
        local a, icon, q = K.ItemLook(id)
        local g = GG.Gain(id)
        c:Card(ix, iy, iw - 4, 24, { flat = true, item = id, fn = function() if Q.GearWhy then Q.GearWhy:Show(id, GG.Role()) end end, tip = { L["Click: why it's better, stat by stat"] } })
        c:Icon(ix + 4, iy + 3, 18, icon, q)
        c:Text(ix + 28, iy + 5, iw - 76, a, 12, q)
        c:Text(ix + iw - 8, iy + 5, 42, gainText(g), 12, GREEN, { right = true })
      end
    end
    local tick = BT:CanTick(e.area)
    for i, b in ipairs(bosses) do
      local dead = BT:Killed(e.area, b.name) or b.nid and today[b.nid] or false
      local nm = Q.Bosses:Name(b)
      c:Card(dx + 3, by, 202, 24, { flat = true, fn = function() BT:ShowBoss(e, b) end, right = tick and function() BT:SetKilled(e.area, b.name, not BT:Killed(e.area, b.name)); HB.Soon() end or nil,
        tip = { nm, b.extra and L["Not in every run: rare, or he only comes when somebody brings something."] or false, tick and L["Click: loot, stats and fight - right-click: tick off / undo"] or L["Click: loot, stats and fight"] } })
      c:Tick(dx + 10, by + 5, dead)
      c:Text(dx + 31, by + 5, 172, nm, 12, dead and "dim" or "text")
      drops(u and b.nid and u.npc[b.nid] or {}, by)
      by = by + lines[i] * 24
      if i < #bosses then c:Rect(dx + 8, by, dw - 16, 1, "line", 0.45) end
    end
    if #rest > 0 then
      c:Rect(dx + 8, by, dw - 16, 1, "line", 0.45)
      c:Text(dx + 31, by + 5, 172, L["Other mobs in there"], 12, "dim")
      drops(rest, by)
    end
    ry = ry + boxH + 16
  end
  -- its quests: what you can still do first
  local ORDER = { log = 1, can = 2, locked = 3, done = 4 }
  local qs = {}
  for _, id in ipairs(e.quests) do
    local i = QS:Info(id)
    if i then local s, why = DG:QuestState(id, lv); qs[#qs + 1] = { id, s, why, i } end
  end
  table.sort(qs, function(a, b) if ORDER[a[2]] ~= ORDER[b[2]] then return ORDER[a[2]] < ORDER[b[2]] end return a[1] < b[1] end)
  if #qs > 0 then
    local rows = ceil(#qs / 2)
    c:Card(dx, ry, dw, rows * 22 + 38)
    c:Text(dx + 12, ry + 10, dw - 24, L["Quests"], 13, "accent")
    for k, q in ipairs(qs) do
      local qx, qy = dx + 6 + ((k - 1) % 2) * floor((dw - 12) / 2), ry + 32 + floor((k - 1) / 2) * 22
      local colr = q[2] == "done" and "dim" or q[2] == "locked" and "dim" or "text"
      c:Card(qx, qy, floor((dw - 12) / 2) - 2, 22, { flat = true, fn = q[2] ~= "done" and function() GG.Focus(q[1]); HB.Soon() end or nil,
        tip = { q[4].title or "?", q[3] and L[q[3]] or false, q[2] ~= "done" and L["Click: the route goes there first"] or nil } })
      if q[2] == "done" then c:Tick(qx + 6, qy + 4, true)
      else c:Icon(qx + 5, qy + 3, 15, q[2] == "log" and "Interface\\GossipFrame\\ActiveQuestIcon" or "Interface\\GossipFrame\\AvailableQuestIcon", nil, { grey = q[2] == "locked" }) end
      c:Text(qx + 26, qy + 4, floor((dw - 12) / 2) - 34, q[4].title or "?", 12, colr)
    end
    ry = ry + rows * 22 + 46
  end
  GG.Hold(false)
  st.jump = st.jump and tab == "you" or nil
  return max(yy, ry)
end })
