-- The big window's Farming page, mobs (user 2026-12-26: "Farming A but on the bottom section add a more info button, and it goes to a page
-- like b farming, but it just gives a full break down of the mobs in the route and on farming A add a tune routes button at the top above the
-- map, that give you a page like Farming C to tune the route"). Three views: the map with every place, everything about one place's mobs, and
-- the sliders that say what counts for you. The places, their loops and what they pay: Grind.lua.
local Q = Questicus
local L = Q.L
local T = Q.T
local D = Q.Data
local HB = Q.Hub
local GG = Q.GearGuide
local GR = Q.Grind
local PG = Q.ProfGuide
local K = T.Kit
local FP = {}
Q.FarmPage = FP
local floor, max, min = math.floor, math.max, math.min
local ICONS = "Interface\\Icons\\"
local GREEN, ORANGE = { 0.25, 1, 0.35 }, { 1, 0.62, 0.25 }

-- ------------------------------------------------------------------ a place in words
function FP.Key(s) return s.i .. ":" .. floor(s.x) .. ":" .. floor(s.y) end
function FP.Name(s, most)
  local t = {}
  for k = 1, min(most or 2, #s.mobs) do t[k] = D:Name("c" .. s.mobs[k][1]) end
  return table.concat(t, ", ")
end
function FP.Levels(s) return s.lo == s.hi and L("Level %s", s.lo) or L("Level %d-%d", s.lo, s.hi) end
function FP.Away(s) return s.go >= 1200 and L["far away"] or L("%d min away", max(1, floor(s.go / 60 + 0.5))) end
-- what it pays an hour: at a vendor, and with the auction house
function FP.Vendor(s) return s.cph or 0 end
function FP.Auction(s) return (s.cph or 0) + (s.pay and s.pay[3] or 0) end
-- the XP you still need, and the whole level's; nil at the last level
local function xpLeft()
  if (Q.player.level or 1) >= 60 then return nil end
  local x, m = UnitXP and UnitXP("player"), UnitXPMax and UnitXPMax("player")
  if Q.Secret(x) or Q.Secret(m) or type(x) ~= "number" or type(m) ~= "number" or m <= 0 then return nil end
  return m - x, m
end
FP.XPLeft = xpLeft
function FP.Time(sec)
  local m = floor(sec / 60 + 0.5)
  if m < 60 then return L("%d min", max(1, m)) end
  return L("%dh %dm", floor(m / 60), m % 60)
end
local function levelIn(xph)
  local left = xpLeft()
  return left and (xph or 0) > 0 and FP.Time(left / xph * 3600) or "-"
end
local function casters(s) return s.casters < 0.01 and L["No casters"] or L("%d%% casters", floor(s.casters * 100 + 0.5)) end
-- a number with what it is under it
local function num(c, x, y, w, big, small, size)
  c:Text(x, y, w, big, size or 18, "text")
  c:Text(x, y + (size or 18) + 6, w, small, 12, "dim")
end
local function careful(s) return L("Careful: %d elites, much higher mobs or enemy guards close by", s.danger) end

-- the place shown: the one you clicked, the one you're farming, else the best
local function current(st, g)
  local list = GR.list or {}
  local mine
  -- (also one further down than the list goes: picked on the "Tune routes" page, or the one you farm after a level)
  for _, l in ipairs({ list, GR.pool or {} }) do
    for _, s in ipairs(l) do
      if s.mobs and FP.Key(s) == st.place then return s end
      if s.mobs and GR.Same(g, s) then mine = s end
    end
  end
  return mine or list[1]
end
-- all the names of a place on the mouse: its title is cut where there's no room
local function names(c, x, y, w, s) c:Card(x, y - 3, w, 21, { flat = true, tip = { FP.Name(s, 8) } }) end
local function view(st, v) return function() st.view, st.mob = v, nil; HB.canvasTop(); HB.Refresh() end end
local function goButton(c, x, y, s, g, o)
  local on = GR.Same(g, s)
  o.sel = true
  return c:Button(x, y, o.w or 0, 28, on and L["Stop"] or L["Start farming here"], function() if on then GR.Stop() else GR.Start(s) end HB.Soon() end, o)
end
-- how it goes while you're there
local function live(c, x, y, w)
  c:Card(x, y, w, 48, { line = "accent", fill = { 0.17, 0.14, 0.12 } })
  c:Text(x + 12, y + 9, w * 0.4, L["You are farming here"], 13, "gold")
  c:Text(x + w - 12, y + 9, w * 0.55, GR.Rate() or L["Your own speed shows after two minutes."], 12, "text", { right = true })
  local left, all = xpLeft()
  if left then c:Bar(x + 12, y + 32, w - 24, 1 - left / all, 7) else c:Text(x + 12, y + 28, w - 24, L["Last level reached"], 12, "dim") end
  return y + 56
end

-- ------------------------------------------------------------------ the map
local function drawMap(c, x, y, W, H, s, list, g, st)
  local map = D:MapPos({ i = s.i, x = s.x, y = s.y })
  c:Card(x, y, W, H, { fill = "bg" })
  if not (map and HB.MapTiles(c, map, x, y, W, H)) then
    c:Text(x + 14, y + 14, W - 28, L["No map for this place: EverArrow shows the way."], 13, "dim", { wrap = true })
    return
  end
  -- (the lines are there for every place of this zone, faint: the mouse only makes them bright, nothing is drawn anew)
  local function loop(p, bright)
    local lines = {}
    local n = #p.stops
    local ax, ay = nil, nil
    for k = 1, n > 2 and n + 1 or n do
      local q = p.stops[(k - 1) % n + 1]
      local a, b = HB.OnMap({ i = p.i, x = q.x, y = q.y }, map)
      if a then
        a, b = x + a * W, y + b * H
        if ax then
          local l = c:Line(ax, ay, a, b, bright and "gold" or { 1, 1, 1 }, 1, bright and 3 or 2, "thin")
          if l then l:SetAlpha(bright and 1 or 0.3); lines[#lines + 1] = l end
        end
      end
      ax, ay = a, b
    end
    return lines
  end
  local pins = {}
  for i, p in ipairs(list) do
    if p ~= s then
      local a, b = HB.OnMap({ i = p.i, x = p.x, y = p.y }, map)
      if a then pins[#pins + 1] = { p, i, x + a * W, y + b * H, loop(p, false) } end
    end
  end
  local a, b = HB.OnMap({ i = s.i, x = s.x, y = s.y }, map)
  if a then
    local at = 0
    for i, p in ipairs(list) do if p == s then at = i end end
    pins[#pins + 1] = { s, at, x + a * W, y + b * H, loop(s, true) }
  end
  for _, e in ipairs(pins) do
    local p, i, px, py, lines = e[1], e[2], e[3], e[4], e[5]
    local on = p == s
    local function bright(v) return function() for _, l in ipairs(lines) do l:SetAlpha(v) end end end
    c:Card(px - 14, py - 14, 28, 28, { flat = true, fn = function() st.place = FP.Key(p); HB.Refresh() end, over = not on and bright(1) or nil, out = not on and bright(0.3) or nil,
      tip = { FP.Name(p, 3), FP.Levels(p) .. ", " .. FP.Away(p), GR.Mix() >= 50 and L("%s/h", GR.Coin(p.cph)) or L("%s XP/h", GR.Num(p.xph)) } })
    -- (user 2026-12-26: "icons a bit rough": drawn in the size they're shown, a soft shadow under them, dark on light and light on dark)
    local s0 = on and 28 or 24
    c:Icon(px - s0 / 2, py - s0 / 2, s0, Q.MEDIA .. "pin", nil, { color = on and T.c.gold or { 0.13, 0.11, 0.09 }, sub = 3 })
    c:Icon(px - s0 / 2, py - s0 / 2, s0, Q.MEDIA .. "pin_ring", nil, { color = on and { 0.13, 0.11, 0.09 } or T.c.accent, sub = 4 })
    c:Text(px - 15, py - 6, 30, i > 0 and tostring(i) or "", 12, on and { 0.10, 0.08, 0.06 } or "text", { center = true })
  end
  local here = D:PlayerPos()
  local hx, hy = HB.OnMap(here, map)
  if hx then c:Icon(x + hx * W - 8, y + hy * H - 8, 16, "Interface\\Minimap\\MinimapArrow", nil, { sub = 5 }) end
  c:Text(x + 9, y + H - 20, W - 18, HB.MapName(map) or "", 12, "text")
end
local function chips(c, x, y, w)
  local set0, mix = GR.Set(), GR.Mix()
  local x0 = x
  if (Q.player.level or 1) < 60 then
    x = x + c:Button(x, y, 0, 24, L["XP"], function() GR.Tune("goal", "xp"); HB.Refresh() end, { sel = mix == 0, tip = { L["XP"], L["The most XP an hour."] } }) + 5
    x = x + c:Button(x, y, 0, 24, L["Gold"], function() GR.Tune("goal", "loot"); HB.Refresh() end,
      { sel = mix == 100, tip = { L["Gold"], L["The most coin an hour: gold, what vendors pay for the drops, skins if you skin."] } }) + 16
  end
  x = x + c:Button(x, y, 0, 24, L["No casters"], function() GR.Tune("casters", "avoid"); HB.Refresh() end, { sel = set0.casters == "avoid" }) + 5
  x = x + c:Button(x, y, 0, 24, L["Casters are fine"], function() GR.Tune("casters", "any"); HB.Refresh() end, { sel = set0.casters == "any" }) + 5
  return x - x0
end
local function mapView(c, w, y, st, H0)
  local g, list = GR.On(), GR.list or {}
  local lw = min(280, floor(w * 0.34))
  local mx = lw + 14
  local W = w - mx
  local used = chips(c, 0, y, w)
  -- (above the map; long languages: on a line of its own)
  local tw, b = c:Button(w, y, 0, 24, L["Tune routes"], view(st, "tune"), { right = true, tip = { L["Tune routes"], L["XP or gold, how far, how many casters: the places line up the way you want."] } })
  if used + tw + 10 > w then y = y + 30; b:ClearAllPoints(); b:SetPoint("TOPRIGHT", c.body, "TOPLEFT", w, -y) end
  y = y + 34
  local s = current(st, g)
  if not s then
    c:Text(0, y, w, GR.finding and L["Looking for the best places..."] or L["No good place found for your level with these settings."], 13, "dim", { wrap = true })
    if g then c:Button(0, y + 30, 0, 26, L["Stop grinding"], function() GR.Stop(); HB.Soon() end, { sel = true }) end
    return y + 66
  end
  -- (you farm another place than the one shown, or one that is on no list any more)
  if g and not GR.Same(g, s) then
    c:Card(0, y, w, 36, { line = "accent", fill = { 0.17, 0.14, 0.12 } })
    local sw = c:Button(w - 8, y + 6, 0, 24, L["Stop grinding"], function() GR.Stop(); HB.Soon() end, { right = true, sel = true })
    c:Text(12, y + 12, w - sw - 34, L("Grinding: %s", GR.MobNames(g)) .. (GR.Rate() and "  -  " .. GR.Rate() or ""), 12, "text")
    y = y + 44
  end
  -- the list
  local gold = GR.Mix() >= 50
  local function worth(p) return gold and p.cph or p.xph end
  local top = 1
  for _, p in ipairs(list) do top = max(top, worth(p)) end
  local shown = min(#list, st.all and #list or 6)
  local yy = y
  for i = 1, shown do
    local p = list[i]
    c:Card(0, yy, lw, 62, { sel = p == s, fn = function() st.place = FP.Key(p); HB.Refresh() end, tip = { FP.Name(p, 6), GR.ZoneOf(p) .. ", " .. FP.Levels(p) .. ", " .. FP.Away(p), p.danger > 0 and careful(p) } })
    c:Text(12, yy + 22, 20, tostring(i), 14, "accent")
    c:Text(34, yy + 9, lw - 106, FP.Name(p), 13, "gold")
    c:Text(34, yy + 27, lw - 106, GR.ZoneOf(p) .. ", " .. FP.Levels(p), 12, "dim")
    c:Bar(34, yy + 48, lw - 46, worth(p) / top, 5)
    c:Text(lw - 11, yy + 9, 70, gold and GR.Coin(p.cph) or GR.Num(p.xph), 14, "text", { right = true })
    c:Text(lw - 11, yy + 27, 70, gold and L["an hour"] or L["XP/h"], 12, "dim", { right = true })
    yy = yy + 66
  end
  if #list > shown then c:Button(0, yy + 2, 0, 24, L("Show all %d", #list), function() st.all = true; HB.Refresh() end); yy = yy + 32 end
  if GR.finding then c:Text(0, yy + 4, lw, L["Looking for the best places..."], 12, "dim"); yy = yy + 22 end
  -- the map: as wide as there is room, never so high that the place under it is out of sight
  local H = floor(W * 668 / 1002)
  local bottom = 152
  if H0 and y + H + bottom > H0 then H = max(200, H0 - y - bottom) end
  local mw = min(W, floor(H * 1002 / 668))
  drawMap(c, mx + floor((W - mw) / 2), y, mw, H, s, list, g, st)
  -- the place
  local by = y + H + 10
  local dy = by + 12
  local on = GR.Same(g, s)
  local bw = goButton(c, w - 12, dy, s, g, { right = true })
  local iw = c:Button(w - 20 - bw, dy, 0, 28, L["More info"], view(st, "info"), { right = true, tip = { L["More info"], L["Every mob of this place: levels, what they cast, what they drop."] } })
  local tx = W - bw - iw - 44
  c:Text(mx + 14, dy, tx, FP.Name(s, 3), 15, "gold"); names(c, mx + 12, dy, tx, s)
  c:Text(mx + 14, dy + 20, tx, GR.ZoneOf(s) .. ", " .. FP.Levels(s) .. ", " .. FP.Away(s), 12, "dim")
  dy = dy + 42
  if on then dy = live(c, mx + 12, dy, W - 24)
  else
    local q = floor((W - 28) / 4)
    local x = mx + 14
    if (Q.player.level or 1) < 60 then
      num(c, x, dy, q - 6, GR.Num(s.xph), L["XP an hour"]); num(c, x + q, dy, q - 6, levelIn(s.xph), L["to your next level"])
      num(c, x + 2 * q, dy, q - 6, GR.Coin(FP.Vendor(s)), L["an hour, at a vendor"])
    else
      num(c, x, dy, q - 6, GR.Coin(FP.Vendor(s)), L["an hour, at a vendor"]); num(c, x + q, dy, q - 6, GR.Coin(FP.Auction(s)), L["an hour, auction house"])
      num(c, x + 2 * q, dy, q - 6, tostring(#s.stops), L["stops"])
    end
    num(c, x + 3 * q, dy, q - 6, tostring(s.n), L("mobs, %d yd round", floor(s.len + 0.5)))
    dy = dy + 48
  end
  if s.danger > 0 then
    local _, h = c:Text(mx + 14, dy, W - 28, careful(s), 12, ORANGE, { wrap = true })
    dy = dy + h + 8
  end
  c:Card(mx, by, W, dy - by, { under = true })
  return max(yy, dy + 8)
end

-- ------------------------------------------------------------------ everything about its mobs
local function spellLook(id)
  local C = C_Spell
  local nm, tex
  if C and C.GetSpellName then local ok, v = pcall(C.GetSpellName, id); if ok and not Q.Secret(v) then nm = v end end
  if C and C.GetSpellTexture then local ok, v = pcall(C.GetSpellTexture, id); if ok and not Q.Secret(v) then tex = v end end
  return type(nm) == "string" and nm ~= "" and nm or nil, tex
end
function FP.Spells(id)
  local out, seen = {}, {}
  local sp = D.db.nspell and D.db.nspell[id]
  for s in pairs(type(sp) == "table" and sp or {}) do
    local nm, tex = spellLook(s)
    if nm and not seen[nm] then seen[nm] = true; out[#out + 1] = { s, nm, tex } end
  end
  table.sort(out, function(a, b) return a[2] < b[2] end)
  return out
end
-- what a vendor pays for it, or nil: nobody knows (the game tells it for an item it has loaded)
local function sellPrice(item)
  local p = D.db.iprice and D.db.iprice[item]
  if type(p) == "table" and tonumber(p[2]) then return tonumber(p[2]) end
  local v = select(11, Q.GetItemInfo(item))
  return not Q.Secret(v) and tonumber(v) or nil
end
-- what it drops: { item, chance (0-1; 0 = not known), price, "auction" / "vendor", worth a kill }, the most worth first
function FP.Drops(id)
  local out, seen = {}, {}
  local l = GR.Drops(id)
  for i = 1, #l - 1, 2 do
    local item, ch = l[i], min(1, (l[i + 1] or 0) / 10000)
    local e = seen[item]
    if e then e[2] = max(e[2], ch) else
      local sell = sellPrice(item)
      local p, how = PG.Worth(item), "auction"
      if not p or p * 0.95 <= (sell or 0) then p, how = sell or 0, sell and "vendor" or "unknown" end
      e = { item, ch, p, how }
      seen[item] = e; out[#out + 1] = e
    end
  end
  for _, e in ipairs(out) do e[5] = e[2] * e[3] end
  table.sort(out, function(a, b) if a[5] ~= b[5] then return a[5] > b[5] end if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
  return out
end
local KIND = { caster = "Casts from afar", ranged = "Shoots from afar", healer = "Heals" }
local TYPES = { Beast = "Beast", Humanoid = "Humanoid", Undead = "Undead", Demon = "Demon", Elemental = "Elemental", Giant = "Giant", Dragonkin = "Dragonkin", Mechanical = "Mechanical" }
local function percent(v) return v <= 0 and "?" or v < 0.01 and ("%.1f%%"):format(v * 100) or ("%d%%"):format(floor(v * 100 + 0.5)) end
local function infoView(c, w, y, st)
  local g = GR.On()
  local s = current(st, g)
  c:Button(0, y, 0, 24, L["Back to the map"], view(st, nil))
  y = y + 34
  if not s then st.view = nil; return y end
  local cur = s.mobs[1][1]
  for _, m in ipairs(s.mobs) do if m[1] == st.mob then cur = m[1] end end
  local lv = Q.player.level or 1
  -- the mob, and the place's numbers beside it
  local mw, mh = min(210, floor(w * 0.28)), 214
  c:Card(0, y, mw, mh, { fill = { 0.13, 0.17, 0.16 } })
  c:Icon(floor(mw / 2) - 24, y + 70, 48, "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01", nil, { alpha = 0.25 })
  c:Model(4, y + 4, mw - 8, mh - 30, cur)
  c:Text(8, y + mh - 21, mw - 16, D:Name("c" .. cur), 12, "text", { center = true })
  local x = mw + 14
  local W = w - x
  local dy = y + 14
  local bw = goButton(c, w - 12, dy, s, g, { right = true })
  c:Text(x + 14, dy, W - bw - 40, FP.Name(s, 4), 17, "gold"); names(c, x + 12, dy, W - bw - 40, s)
  c:Text(x + 14, dy + 24, W - bw - 40, GR.ZoneOf(s) .. ", " .. FP.Levels(s) .. ", " .. FP.Away(s), 12, "dim")
  dy = dy + 54
  local q = floor((W - 28) / 3)
  if lv < 60 then num(c, x + 14, dy, q - 8, GR.Num(s.xph), L["XP an hour"], 24); num(c, x + 14 + q, dy, q - 8, levelIn(s.xph), L["to your next level"], 24)
  else num(c, x + 14, dy, q - 8, tostring(s.n), L["mobs"], 24); num(c, x + 14 + q, dy, q - 8, GR.Coin(FP.Vendor(s)), L["an hour, at a vendor"], 24) end
  num(c, x + 14 + 2 * q, dy, q - 8, GR.Coin(FP.Auction(s)), L["an hour, auction house"], 24)
  dy = dy + 62
  -- where the coin comes from
  local pay = s.pay or { s.cph, 0, 0 }
  c:Text(x + 14, dy, W - 28, L("Coins %s, vendor %s, auction house %s more", GR.Coin(pay[1]), GR.Coin(pay[2]), GR.Coin(pay[3])), 12, "text")
  dy = dy + 20
  c:Text(x + 14, dy, W - 28, L("About %d mobs at %d stops, a loop of %d yards", s.n, #s.stops, floor(s.len + 0.5)) .. ". " .. casters(s) .. ".", 12, "dim")
  dy = dy + 20
  if s.danger > 0 then c:Text(x + 14, dy, W - 28, careful(s), 12, ORANGE) end
  c:Card(x, y, W, mh, { under = true })
  y = y + mh + 12
  if GR.Same(g, s) then y = live(c, 0, y, w) + 4 end
  -- every kind of mob
  c:Text(0, y, w, L["Who is there"], 14, "accent")
  c:Text(w, y + 1, w * 0.6, L["Click one: what it drops and casts"], 12, "dim", { right = true })
  y = y + 24
  local names = { { L["Here"], 0.55 }, { L["XP a kill"], 0.68 }, { L["Coins"], 0.79 }, { L["Loot, vendor"], 0.9 }, { L["Loot, auction"], 1 } }
  if lv >= 60 then table.remove(names, 2) end
  for _, n in ipairs(names) do c:Text(w * n[2] - 12, y, w * 0.13, n[1], 12, "dim", { right = true }) end
  y = y + 20
  local all = 0
  for _, m in ipairs(s.mobs) do all = all + m[2] end
  for _, m in ipairs(s.mobs) do
    local id, n = m[1], m[2]
    local r = D.db.npc[id] or {}
    local lo, hi = r[3] or 0, r[4] or 0
    local kind, ct = GR.KindOf(id), D.db.ctype and D.db.ctype[id]
    local part = GR.Part(id) or { 0, 0, 0 }
    c:Card(0, y, w, 48, { sel = id == cur, fn = function() st.mob = id; HB.Refresh() end })
    c:Face(8, y + 7, 34, { nid = id, name = D:Name("c" .. id) }, {})
    c:Text(52, y + 9, w * 0.42 - 52, D:Name("c" .. id), 13, "gold")
    local type_ = ct and TYPES[ct[1]]
    c:Text(52, y + 27, w * 0.42 - 52, (lo == hi and L("Level %s", lo) or L("Level %d-%d", lo, hi)) .. (type_ and ", " .. L[type_] or "") .. (kind and ", " .. Q.Color("ff9e40", L[KIND[kind]]) or ""), 12, "dim")
    local v = { L("%dx", max(1, floor(n + 0.5))), GR.Num(GR.MobXP(lv, (lo + hi) / 2)), GR.Coin(part[1]), GR.Coin(part[2]), GR.Coin(part[2] + part[3]) }
    if lv >= 60 then table.remove(v, 2) end
    for i, e in ipairs(names) do c:Text(w * e[2] - 12, y + 17, w * 0.13, v[i], 13, "text", { right = true }) end
    y = y + 52
  end
  -- the one you clicked
  y = y + 8
  local half = floor(w * 0.64)
  local drops, spells = FP.Drops(cur), FP.Spells(cur)
  c:Text(0, y, half, L("%s drops", D:Name("c" .. cur)), 14, "accent")
  c:Text(half + 16, y, w - half - 16, L["It casts"], 14, "accent")
  y = y + 24
  local dy2, sy = y, y
  local cw = floor((half - 6) / 2)
  local shown = min(#drops, st.drops == cur and 60 or 14)
  for i = 1, shown do
    local e = drops[i]
    local nm, icon, ql, there = K.ItemLook(e[1])
    if not there then HB.loading = true end
    local cx, cy = ((i - 1) % 2) * (cw + 6), y + floor((i - 1) / 2) * 42
    c:Card(cx, cy, cw, 38, { item = e[1], tip = { e[4] == "auction" and L("Auction house: %s", PG.Coin(e[3])) or e[4] == "vendor" and L("A vendor pays %s", PG.Coin(e[3])) or L["price not known"] } })
    c:Icon(cx + 6, cy + 6, 26, icon, ql)
    c:Text(cx + 40, cy + 6, cw - 100, nm, 12, ql)
    c:Text(cx + 40, cy + 21, cw - 100, e[3] > 0 and (PG.Coin(e[3]) .. (e[4] == "auction" and ", " .. L["auction house"] or "")) or e[4] == "unknown" and L["price not known"] or L["can't be sold"], 12, "dim")
    c:Text(cx + cw - 8, cy + 12, 56, percent(e[2]), 13, "text", { right = true })
    dy2 = cy + 42
  end
  if #drops == 0 then c:Text(0, y, half, L["Nothing known yet."], 12, "dim"); dy2 = y + 20 end
  if #drops > shown then c:Button(0, dy2 + 2, 0, 24, L("Show all %d", #drops), function() st.drops = cur; HB.Refresh() end); dy2 = dy2 + 30 end
  for _, e in ipairs(spells) do
    c:Icon(half + 16, sy + 2, 22, e[3], true)
    c:Text(half + 46, sy + 7, w - half - 46, e[2], 12, "text")
    sy = sy + 30
  end
  if #spells == 0 then c:Text(half + 16, sy, w - half - 16, L["Nothing: it only hits."], 12, "dim"); sy = sy + 20 end
  return max(dy2, sy) + 8
end

-- ------------------------------------------------------------------ tune the routes
local CAST = { "avoid", "few", "any" }
local CASTN = { avoid = "None", few = "A few", any = "Any" }
FP.FAR = { 2, 5, 10, 15, 20, 30 }         -- minutes; after the last one: any
local function tuneView(c, w, y, st)
  local set0, g = GR.Set(), GR.On()
  local lv = Q.player.level or 1
  c:Button(0, y, 0, 24, L["Back to the map"], view(st, nil))
  if GR.finding then c:Text(w, y + 6, w * 0.6, L["Looking for the best places..."], 12, "dim", { right = true }) end
  y = y + 36
  local lw, rw = min(200, floor(w * 0.25)), min(230, floor(w * 0.28))
  -- the sliders
  local yy = y
  c:Text(0, yy, lw, L["What counts for you?"], 14, "accent"); yy = yy + 28
  local function range(name, word, lo, hi, get, set, note)
    c:Text(0, yy, lw - 84, L[name], 13, "text"); c:Text(lw, yy, 90, word, 12, "gold", { right = true })
    c:Range(0, yy + 18, lw, lo, hi, get, function(v) set(v); HB.Soon(0.05) end)
    local _, h = c:Text(0, yy + 42, lw, L[note], 12, "dim", { wrap = true })
    yy = yy + 42 + h + 18
  end
  local mix = GR.Mix()
  if lv < 60 then range("XP or gold", mix < 25 and L["XP"] or mix > 75 and L["Gold"] or L["Both"], 0, 10, function() return GR.Mix() / 10 end, function(v) GR.Tune("mix", v * 10) end, "Left XP, right gold.") end
  local far = #FP.FAR + 1
  for i, m in ipairs(FP.FAR) do if set0.far == m then far = i end end
  range("How far", FP.FAR[far] and L("up to %d min", FP.FAR[far]) or L["Any"], 1, #FP.FAR + 1, function() local at = #FP.FAR + 1; for i, m in ipairs(FP.FAR) do if GR.Set().far == m then at = i end end return at end,
    function(v) GR.Tune("far", FP.FAR[v]) end, "Places further away drop out.")
  local cast = set0.casters == "any" and 3 or set0.casters == "few" and 2 or 1
  range("Casters", L[CASTN[CAST[cast]]], 1, 3, function() local s = GR.Set().casters; return s == "any" and 3 or s == "few" and 2 or 1 end, function(v) GR.Tune("casters", CAST[v] or "avoid") end, "How many of them may cast.")
  local mins = tonumber(set0.min) or 45
  range("Your time", FP.Time(mins * 60), 1, 12, function() return (tonumber(GR.Set().min) or 45) / 15 end, function(v) GR.Set().min = v * 15 end, "What it adds up to in that time.")
  c:Button(0, yy, 0, 24, L["As it came"], function() local s = GR.Set(); s.min = nil; s.far = nil; s.casters = "avoid"; GR.Tune("goal", "xp"); HB.Refresh() end,
    { dim = true, tip = { L["As it came"], L["XP, any distance, no casters."] } })
  yy = yy + 32
  -- every place as a dot: higher = better for you, left = closer
  local list = {}
  for _, s in ipairs(GR.pool or {}) do if s.mobs and s.vx and #list < 12 then list[#list + 1] = s end end
  local cur = current(st, g)
  local cx, W = lw + 18, w - lw - rw - 36
  local H = 270
  c:Text(cx, y, W, L["Higher is better, left is closer"], 14, "accent")
  local cy = y + 26
  c:Card(cx, cy, W, H, { fill = "bg" })
  for i = 1, 3 do c:Rect(cx + 1, cy + floor(H * i / 4), W - 2, 1, "line", 0.5) end
  if #list == 0 then c:Text(cx + 14, cy + 14, W - 28, GR.finding and L["Looking for the best places..."] or L["No good place found for your level with these settings."], 12, "dim", { wrap = true }) end
  local best, low, span = nil, nil, 1
  for _, s in ipairs(list) do best, low, span = max(best or s.rank, s.rank), min(low or s.rank, s.rank), max(span, min(1800, s.go)) end
  local at = {}
  for i = #list, 1, -1 do
    local s = list[i]
    local on = s == cur
    local r = max(11, min(18, 6 + floor(math.sqrt(s.n) * 2)))
    local px = cx + 22 + min(1800, s.go) / span * (W - 44)
    local py = cy + H - 24 - ((best > low) and (s.rank - low) / (best - low) or 1) * (H - 48)
    -- (one on top of another: a step to the side)
    for _ = 1, 6 do
      local hit
      for _, q in ipairs(at) do if (q[1] - px) ^ 2 + (q[2] - py) ^ 2 < (q[3] + r) ^ 2 * 0.8 then hit = q end end
      if not hit then break end
      px = px + (hit[1] > cx + W / 2 and -1 or 1) * (r + 4)
    end
    px = max(cx + r + 4, min(cx + W - r - 4, px))
    at[#at + 1] = { px, py, r }
    c:Card(px - r, py - r, 2 * r, 2 * r, { flat = true, fn = function() st.place = FP.Key(s); HB.Refresh() end,
      tip = { FP.Name(s, 3), GR.ZoneOf(s) .. ", " .. FP.Levels(s) .. ", " .. FP.Away(s), lv < 60 and L("%s XP/h", GR.Num(s.xph)) or false, s.out and L["Too far away for your setting."] or s.many and L["Too many casters for your setting."] or false } })
    c:Icon(px - r, py - r, 2 * r, Q.MEDIA .. "dot", nil, { color = on and T.c.text or T.c.accent, sub = 3, alpha = (s.out or s.many) and 0.35 or 1 })
    c:Icon(px - r + 2, py - r + 2, 2 * r - 4, Q.MEDIA .. "dot", nil, { color = on and T.c.accent or { 0.25, 0.19, 0.15 }, sub = 4, alpha = (s.out or s.many) and 0.5 or 1 })
    c:Text(px - 15, py - 6, 30, tostring(i), 12, "text", { center = true })
  end
  cy = cy + H + 6
  c:Text(cx, cy, W * 0.3, L["here"], 12, "dim"); c:Text(cx + W / 2 - W * 0.2, cy, W * 0.4, L["bigger: more mobs"], 12, "dim", { center = true })
  c:Text(cx + W, cy, W * 0.3, L("%d min away", max(1, floor(span / 60 + 0.5))), 12, "dim", { right = true })
  cy = cy + 24
  local cw = floor((W - 6) / 2)
  for i = 1, min(6, #list) do
    local s = list[i]
    local bx, by = cx + ((i - 1) % 2) * (cw + 6), cy + floor((i - 1) / 2) * 48
    c:Card(bx, by, cw, 44, { sel = s == cur, fn = function() st.place = FP.Key(s); HB.Refresh() end, tip = { FP.Name(s, 6) } })
    c:Text(bx + 9, by + 7, cw - 18, i .. ". " .. FP.Name(s), 12, "gold")
    c:Text(bx + 9, by + 24, cw - 18, (lv < 60 and L("%s XP/h", GR.Num(s.xph)) .. ", " or "") .. L("%s/h", GR.Coin(s.cph)), 12, "dim")
  end
  cy = cy + math.ceil(min(6, #list) / 2) * 48
  -- what the one you picked brings in your time
  local x, ry = w - rw, y + 14
  if cur then
    c:Text(x + 14, ry, rw - 28, FP.Name(cur, 3), 15, "gold"); names(c, x + 12, ry, rw - 26, cur); ry = ry + 21
    c:Text(x + 14, ry, rw - 28, GR.ZoneOf(cur) .. ", " .. FP.Levels(cur), 12, "dim"); ry = ry + 26
    c:Rect(x + 14, ry, rw - 28, 1, "line", 0.8); ry = ry + 12
    c:Text(x + 14, ry, rw - 28, L("In %s you get", FP.Time(mins * 60)), 13, "accent"); ry = ry + 24
    local h, half = mins / 60, floor((rw - 28) / 2)
    if lv < 60 then
      local _, whole = xpLeft()
      num(c, x + 14, ry, half - 6, GR.Num(cur.xph * h), L["XP"]); num(c, x + 14 + half, ry, half, whole and ("%d%%"):format(floor(cur.xph * h / whole * 100 + 0.5)) or "-", L["of a level"]); ry = ry + 48
    end
    num(c, x + 14, ry, half - 6, GR.Coin(FP.Vendor(cur) * h), L["at a vendor"]); num(c, x + 14 + half, ry, half, GR.Coin(FP.Auction(cur) * h), L["auction house"]); ry = ry + 50
    c:Rect(x + 14, ry, rw - 28, 1, "line", 0.8); ry = ry + 12
    for k = 1, min(5, #cur.mobs) do
      c:Text(x + 14, ry, rw - 70, D:Name("c" .. cur.mobs[k][1]), 12, "text"); c:Text(x + rw - 14, ry, 40, L("%dx", max(1, floor(cur.mobs[k][2] + 0.5))), 12, "dim", { right = true }); ry = ry + 19
    end
    c:Text(x + 14, ry + 2, rw - 28, casters(cur) .. ", " .. FP.Away(cur), 12, "dim"); ry = ry + 22
    if cur.danger > 0 then local _, dh = c:Text(x + 14, ry, rw - 28, careful(cur), 12, ORANGE, { wrap = true }); ry = ry + dh + 6 end
    c:Button(x + 14, ry + 6, rw - 28, 26, L["More info"], view(st, "info")); ry = ry + 36
    goButton(c, x + 14, ry + 2, cur, g, { w = rw - 28 }); ry = ry + 42
    c:Card(x, y, rw, ry - y, { under = true })
  end
  return max(yy, cy, ry) + 6
end

function HB.MobsPage(c, w, y, st, h)
  GR.Fresh()
  if st.view == "tune" then return tuneView(c, w, y, st) end
  if st.view == "info" then return infoView(c, w, y, st) end
  return mapView(c, w, y, st, h)
end
