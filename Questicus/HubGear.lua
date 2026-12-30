-- The big window's gear pages before level 60 (user 2026-12-23): the Gearing guide's "Best in slot" (was "Next upgrades") and "All Options" (was "Best in slot"), the
-- gauge of how well geared you are, and the options for the slot you pick on the Character page. What they show comes from
-- GearLevel.lua; from 60 on (or under "Level 60") HubPages.lua's lists take over.
local Q = Questicus
local L = Q.L
local T = Q.T
local HB = Q.Hub
local GG = Q.GearGuide
local GV = Q.GearLevel
local K = T.Kit
local floor, max, min = math.floor, math.max, math.min
local num = Q.Gear.Num
local GREEN = { 0.25, 1, 0.35 }
local ICONS = "Interface\\Icons\\"

-- ------------------------------------------------------------------ the gauge
-- from poorly geared to twinked out: red, orange, yellow, green, blue, purple - like the game's own item colours
local COLORS = { { 0.15, { 0.85, 0.25, 0.2 } }, { 0.35, { 0.95, 0.55, 0.2 } }, { 0.55, { 0.95, 0.85, 0.3 } }, { 0.72, { 0.3, 0.85, 0.35 } }, { 0.9, { 0.25, 0.6, 1 } }, { 9, { 0.72, 0.4, 1 } } }
-- (what you wear is still being fetched: no word on it yet - but not for ever)
local waitAt
function HB.Gauge(c, x, y, w, fn)
  local g, loading = GV.Gauge()
  if loading then HB.loading = true end
  if not g then return 0 end
  local now = GetTime and GetTime() or 0
  waitAt = loading and (waitAt or now) or nil
  if loading and now - waitAt < 6 then
    HB.Soon(2)
    c:Card(x, y, w, 76, {})
    c:Text(x + 14, y + 30, w - 28, L["Loading items..."], 13, "dim")
    return 76
  end
  local col
  for _, k in ipairs(COLORS) do if g.f < k[1] then col = k[2]; break end end
  local lv = Q.player.level or 1
  local tip = { L[g.word],
    L("The item level of what you wear, on average: %.1f. Quests around level %d give %.1f, the best you could wear now is about %d.", g.avg, lv, g.usual, floor(g.top + 0.5)),
    g.empty > 0 and L("%d slots are empty: they count as 0.", g.empty) or false,
    L("Score: what your gear's stats are worth to your spec, %s points. The best of every slot at your level together: %s.", num(g.score), num(g.best)) }
  c:Card(x, y, w, 76, { fn = fn, tip = tip })
  c:Text(x + 14, y + 11, 230, L[g.word], 15, col)
  c:Text(x + w - 14, y + 13, w - 262, L("Item level %.1f", g.avg) .. "  -  " .. L("Score %s of %s", num(g.score), num(g.best)), 12, "text", { right = true })
  local bx, bw, by = x + 14, w - 28, y + 38
  -- (the zones faint, what you have in full)
  c:Round(bx, by, bw, 9, { 0, 0, 0 }, 0.75)
  local from = 0
  for _, k in ipairs(COLORS) do
    local to = min(1, k[1])
    c:Rect(bx + 1 + (bw - 2) * from, by + 1, max(0.001, (bw - 2) * (to - from) - 1), 7, k[2], 0.22)
    local have = min(to, g.f)
    if have > from then c:Rect(bx + 1 + (bw - 2) * from, by + 1, (bw - 2) * (have - from), 7, k[2], 1) end
    from = to
  end
  local mid = floor(bx + bw * GV.MID)
  c:Rect(mid, by - 3, 2, 15, "text", 0.8)
  c:Text(bx, y + 55, mid - bx - 120, L["poor"], 11, "dim")
  c:Text(mid - 110, y + 55, 220, L("usual at level %d: %.1f", lv, g.usual), 11, "dim", { center = true })
  c:Text(bx + bw, y + 55, 240, L("best there is: %d", floor(g.top + 0.5)), 11, "dim", { right = true })
  return 76
end

-- prices and what's up for sale are only as new as the last look at the auction house (user 2026-12-23: "Disclaim somewhere on
-- character/gearing guide to open auction house for most accurate prices/available options"); returns its height
function HB.AuctionNote(c, x, y, w)
  if not (_G.EyeKneed or _G.Auctionator) then return 0 end      -- (nobody there to look at the prices)
  local at = Q.ProfGuide.LastScan()
  local bw = w > 420 and c:Button(x + w, y - 4, 0, 20, L["Take me to an auction house"], function() Q.Places.Auction() end, { right = true, dim = true }) + 10 or 0
  local _, h = c:Text(x, y, w - bw, L["Open an auction house for the most accurate prices and options."] .. (at and " " .. L("Last scan: %s", Q.ProfGuide.When(at)) or ""), 11, "dim", { wrap = true })
  -- (a narrow column: under it)
  if bw == 0 then c:Button(x, y + h + 5, 0, 20, L["Take me to an auction house"], function() Q.Places.Auction() end, { dim = true }); h = h + 25 end
  return math.max(h, 16) + 8
end

-- what you want to spend there: the most for an item, for all together, and the order of the lists; returns its height
function HB.BudgetBar(c, x, y, w, sort)
  if not (_G.EyeKneed or _G.Auctionator) then return 0 end
  local B = Q.GearBudget
  local bx, by = x, y
  local function room(n) if bx > x and bx + n > x + w then bx, by = x, by + 28 end end
  local function field(label, key, tip)
    local fs = c:Text(bx, by + 5, 0, label, 12, "dim")
    local tw = floor((fs:GetStringWidth() or 80) + 0.5)
    if bx > x and bx + tw + 90 > x + w then bx, by = x, by + 28; fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", c.body, "TOPLEFT", bx, -by - 5) end
    c:Input(bx + tw + 8, by, 76, 22, B.Text(tonumber(Q.char[key])), function(text)
      local v = B.Parse(text)
      if v == false then Q:Print(L["Type an amount like 5g, 2g 50s or 80s. Empty: no limit."]) else B.Set(key, v) end
      HB.Soon()
    end, { hint = L["no limit"], tip = { label, tip, L["Type an amount like 5g, 2g 50s or 80s. Empty: no limit."] } })
    bx = bx + tw + 8 + 76 + 16
  end
  field(L["Max per item"], "gearMax", L["Auction house items that cost more aren't suggested."])
  field(L["Total budget"], "gearBudget", L["The suggested auction house items together cost no more than this."])
  if sort then
    room(130)
    c:Button(bx, by, 0, 22, B.Sorting() == "cheap" and L["Sort: cheapest first"] or L["Sort: best first"], function() B.Turn(); HB.Refresh() end,
      { sel = B.Sorting() == "cheap", tip = { L["Click: best first or cheapest first"], L["By what it costs at the auction house; quests, dungeons and vendors count as free."] } })
  end
  local h = by - y + 30
  if B.Cap() and not B.Ready() then
    local _, th = c:Text(x, y + h, w, L["No auction house prices yet: your limits start working once you have opened one."], 11, "accent", { wrap = true })
    h = h + th + 6
    c:Button(x, y + h, 0, 22, L["Take me to an auction house"], function() Q.Places.Auction() end)
    h = h + 30
  end
  return h
end
-- "Auction house: 3g 20s of your 10g"; returns its height
function HB.SpentLine(c, x, y, w, spent)
  if not spent then return 0 end
  c:Text(x, y, w, L("Auction house pieces: %s of your %s", spent > 0 and Q.GearBudget.Text(spent) or "0g", Q.GearBudget.Text(Q.GearBudget.Total())), 12, "gold")
  return 20
end
function HB.DearLine(c, x, y, w, n)
  if not n or n == 0 then return 0 end
  local _, h = c:Text(x, y, w, Q.GearBudget.DearText(n), 12, "dim", { wrap = true })
  return h + 8
end

-- ------------------------------------------------------------------ level range and kinds
-- "Level - 4 + to - 16 +"; returns its height
local function rangeBar(c, x, y, w)
  local lo, hi = GV.Range()
  local bx = x
  local function step(which, v)
    local function b(t, by, tip) bx = bx + c:Button(bx, y, 20, 20, t, function() GV.Shift(which, by * ((IsShiftKeyDown and IsShiftKeyDown()) and 5 or 1)); HB.Refresh() end, { tip = tip }) end
    b("-", -1, L["Shift: 5 levels at a time"])
    c:Text(bx, y + 4, 26, tostring(v), 12, "text", { center = true }); bx = bx + 26
    b("+", 1, L["Shift: 5 levels at a time"])
  end
  local fs = c:Text(bx, y + 4, 0, L["Levels"], 12, "dim")
  bx = bx + (fs:GetStringWidth() or 40) + 8
  step("lo", lo)
  c:Text(bx, y + 4, 16, "-", 12, "dim", { center = true }); bx = bx + 16
  step("hi", hi)
  if type(Q.char.gearRange) == "table" then c:Button(bx + 8, y, 20, 20, "x", function() GV.ResetRange(); HB.Refresh() end, { dim = true, tip = L["Back to a little below and a little above your level"] }) end
  return 24
end
local function kindsOn()
  local off = type(Q.char.gearKindsOff) == "table" and Q.char.gearKindsOff or {}
  local out = {}
  for _, k in ipairs(GV.KINDS) do if not off[k] then out[k] = true end end
  return out, off
end
HB.GearKinds = kindsOn
local function kindBar(c, x, y)
  local on, off = kindsOn()
  for i, k in ipairs(GV.KINDS) do
    local bx = x + (i - 1) * 30
    local what = k == "p" and L["Battleground reputations and quests, their supply officers and honor. Off: PvP items aren't suggested anywhere but on the PvP page."] or nil
    c:Card(bx, y, 26, 26, { sel = on[k], tip = { L[GV.KIND_NAME[k]], on[k] and L["Click: leave these out"] or L["Click: show these too"], what }, fn = function()
      off[k] = not off[k] or nil
      Q.char.gearKindsOff = off
      GG.Stale()
      HB.Refresh()
    end })
    c:Icon(bx + 4, y + 4, 18, GV.KIND_ICON[k], k ~= "q" and true or nil, { grey = not on[k], alpha = on[k] and 1 or 0.35 })
  end
  return 30
end

function HB.NothingText()
  return L["Nothing for your spec in these levels. Widen them, or switch more sources on."] .. (kindsOn().c and " " .. L["Crafted: only what your own professions make."] or "")
end

-- ------------------------------------------------------------------ the Character page: options for a slot
-- the options for one or more slots within your range and kinds, best first
function HB.OptionList(slots)
  local lo, hi = GV.Range()
  local out, dear = {}, 0
  for _, s in ipairs(slots) do
    local l, loading, d = GV.Options(s, lo, hi, (kindsOn()))
    dear = dear + d
    if loading then HB.loading = true end
    for _, x in ipairs(l) do out[#out + 1] = x end
  end
  -- (one-handed and two-handed: a two-hander's score stands for both hands, so by what each gains you)
  if #slots > 1 then table.sort(out, function(a, b) if a.gain ~= b.gain then return a.gain > b.gain end return a.id < b.id end) end
  return Q.GearBudget.Sort(out, Q.GearBudget.Cost), dear
end
function HB.OptionPanel(c, x, y, w, slots, pick, least, close)
  local role = GG.Role()
  local yy = y + 12
  c:Text(x + 12, yy, w - 50, L("Best for: %s", #slots > 1 and L["Main hand"] or L[GG.SLOT_NAMES[slots[1]]]), 13, "accent")
  c:Button(x + w - 8, y + 6, 22, 22, "x", close, { right = true, dim = true, tip = L["Close"] })
  yy = yy + 24
  -- what you wear there
  if pick.link then
    local s = Q.Gear.WornScore(pick.inv or 0, role)
    local nm, _, q = K.ItemLook(pick.id)
    c:Text(x + 12, yy, w - 84, L("You wear: %s", nm), 12, q)
    c:Text(x + w - 10, yy, 70, s and num(s) or "...", 12, "text", { right = true })
  else c:Text(x + 12, yy, w - 24, L["Nothing worn there yet"], 12, "dim") end
  yy = yy + 22
  yy = yy + rangeBar(c, x + 10, yy, w - 20)
  yy = yy + kindBar(c, x + 10, yy) + 2
  if (kindsOn()).a then yy = yy + HB.AuctionNote(c, x + 12, yy + 2, w - 24); yy = yy + HB.BudgetBar(c, x + 12, yy, w - 24, true) end
  local l, dear = HB.OptionList(slots)
  local st = HB.St("char")
  local n = min(#l, st.more and 40 or 10)
  local lv = Q.player.level or 1
  for i = 1, n do
    local o = l[i]
    local nm, icon, q, there = K.ItemLook(o.id)
    if not there then HB.loading = true end
    local sf = GV.SuffixText(o)
    -- (a random enchantment: its name on a line of its own - it's what to look for, and the panel is narrow)
    local of = o.suffix and GV.SuffixName(o.id, o.suffix)
    local link = GV.SuffixLink(o.id, o.suffix)
    local more = (of and 14 or 0) + (sf and 14 or 0)
    c:Card(x + 5, yy, w - 10, 40 + more, { flat = not o.worn, item = o.id, link = link, tip = function() return HB.OptionTip(o) end, line = o.worn and GREEN or nil,
      fn = function() HB.Press(o.id, o) end,
      right = function() if Q.GearWhy then Q.GearWhy:Show(link or o.id, role) end end })
    c:Icon(x + 11, yy + 5, 30, icon, q)
    c:Icon(x + 31, yy + 23, 13, GV.KIND_ICON[o.kind], o.kind ~= "q" and true or nil, { sub = 2 })
    c:Text(x + 50, yy + 5, w - 116, nm, 12, q)
    local ty = yy + 22
    if of then c:Text(x + 50, ty - 2, w - 116, of, 12, q); ty = ty + 14 end
    -- (the stats: all the way to the right, below the gain)
    if sf then c:Text(x + 50, ty, of and w - 62 or w - 116, sf, 11, GREEN); ty = ty + 14 end
    c:Text(x + 50, ty, sf and of and w - 62 or w - 116, (o.need > lv and L("level %d", o.need) .. " - " or "") .. (GV.Where(o, true)), 11, o.need > lv and "accent" or "dim")
    c:Text(x + w - 12, yy + 5, 54, num(o.score), 12, "text", { right = true })
    c:Text(x + w - 12, yy + 22, 54, o.worn and L["worn"] or num(o.gain, true), 11, o.worn and "good" or o.gain > 0 and GREEN or "dim", { right = true })
    yy = yy + 42 + more
  end
  if #l == 0 then
    local _, h = c:Text(x + 12, yy, w - 24, HB.loading and L["Loading items..."] or HB.NothingText(), 12, "dim", { wrap = true })
    yy = yy + h + 8
  elseif #l > 10 then
    c:Button(x + 12, yy + 4, w - 24, 22, st.more and L["Show fewer"] or L("Show more (%d)", min(#l, 40) - 10), function() st.more = not st.more or nil; HB.Refresh() end)
    yy = yy + 32
  end
  if dear > 0 then yy = yy + 4; yy = yy + HB.DearLine(c, x + 12, yy, w - 24, dear) end
  local h = max(least, yy - y + 6)
  c:Card(x, y, w, h, { under = true })
  return h
end

-- ------------------------------------------------------------------ the Gearing guide before 60
local function nextPage(c, w, y)
  y = y + HB.Gauge(c, 0, y, w) + 8
  y = y + HB.AuctionNote(c, 0, y, w)
  y = y + HB.BudgetBar(c, 0, y, w, true)
  local lw = w - 266
  local yy = y
  local function rows(title, l, loading, none, lead, spent)
    if loading then HB.loading = true end
    c:Text(0, yy, lw, title, 13, "accent"); yy = yy + 22
    yy = yy + HB.SpentLine(c, 0, yy, lw, spent)
    for i, x in ipairs(Q.GearBudget.Sort(l, Q.GearBudget.Cost)) do
      yy = yy + HB.ItemRow(c, 0, yy, lw, x.id, { x = x, sel = lead and i == 1, sub = L[GG.SLOT_NAMES[x.slot]] .. "  -  " .. (x.need > (Q.player.level or 1) and L("level %d", x.need) .. "  -  " or "") .. GV.Where(x) }) + 6
    end
    if #l == 0 then local _, h = c:Text(0, yy, lw, loading and L["Loading items..."] or none, 12, "dim", { wrap = true }); yy = yy + h + 8 end
    yy = yy + 6
  end
  local l1, d1, spent = GV.Next(8)
  rows(L["Your next best pieces"], l1, d1, L["Nothing for your level beats what you wear."], true, spent)
  local l2, d2 = GV.Soon(5)
  rows(L["Coming up in the next levels"], l2, d2, (Q.player.level or 1) >= 59 and L["The next level is 60: its lists are under Level 60."] or L["Nothing better in the next few levels."])
  local ry = y
  ry = ry + HB.DungeonCard(c, w - 254, ry, 254)
  if ry > y then ry = ry + 8 end
  ry = ry + HB.StatsCard(c, w - 254, ry, 254) + 8
  return max(yy, ry)
end
local function slotPage(c, w, y, st)
  local on = kindsOn()
  local lo, hi = GV.Range()
  -- (each slot with its best gain in the range)
  local avail, best = {}, {}
  for _, s in ipairs(GG.SLOTS) do
    if s ~= "relic" then
      local l, loading, out = GV.Options(s, lo, hi, on)
      if loading then HB.loading = true end
      -- (a slot with nothing but what isn't for sale stays: its page says so)
      if #l > 0 or out > 0 or st.slot == s then avail[#avail + 1] = s; best[s] = l end
    end
  end
  local cur = st.slot or avail[1]
  local yy = y
  for _, s in ipairs(avail) do
    local gain, have
    for _, x in ipairs(best[s]) do if x.worn then have = true elseif not gain or x.gain > gain then gain = x.gain end end
    c:Card(0, yy, 188, 27, { flat = s ~= cur, sel = s == cur, fn = function() st.slot, st.moreKind = s, nil; HB.canvasTop(); HB.Refresh() end })
    c:Icon(5, yy + 3, 20, ICONS .. HB.GEAR_ICON[s], true)
    c:Text(34, yy + 7, 114, L[GG.SLOT_NAMES[s]], 12, "text")
    if gain and gain > 0.05 then c:Text(182, yy + 7, 50, num(gain, true), 12, GREEN, { right = true })
    elseif have then c:Tick(166, yy + 6, true, 14) end
    yy = yy + 29
  end
  local mx, mw = 200, w - 200
  local my = y
  my = my + rangeBar(c, mx, my + 3, 300)
  kindBar(c, w - #GV.KINDS * 30 + 4, y)
  c:Switch(w - 34, y + 34, st.upOnly == true, function() st.upOnly = not st.upOnly or nil; HB.Refresh() end)
  c:Text(w - 40, y + 36, 120, L["Upgrades only"], 12, "dim", { right = true })
  my = y + 36
  if not cur then
    local _, h = c:Text(mx, my, mw, HB.NothingText(), 13, "dim", { wrap = true })
    return max(yy, my + h)
  end
  local inv = ({ head = 1, neck = 2, shoulder = 3, back = 15, chest = 5, wrist = 9, hands = 10, waist = 6, legs = 7, feet = 8, finger = 11, trinket = 13, onehand = 16, offhand = 17, twohand = 16, ranged = 18 })[cur]
  local worn, link = GG.WornAt(inv)
  local s0 = link and Q.Gear.WornScore(inv, GG.Role())
  c:Text(mx, my, mw - 170, L[GG.SLOT_NAMES[cur]] .. ". " .. (worn and L("You wear: %s", (K.ItemLook(worn))) .. (s0 and "  (" .. L("score %s", num(s0)) .. ")" or "") or L["Nothing worn there yet"]), 12, "dim")
  my = my + 24
  if on.a then my = my + HB.AuctionNote(c, mx, my - 4, mw); my = my + HB.BudgetBar(c, mx, my, mw, true) end
  -- by where it comes from, each best first
  local any
  for _, k in ipairs(GV.KINDS) do
    if on[k] then
      local l = {}
      local all, _, dear = GV.Options(cur, lo, hi, { [k] = true })
      for _, x in ipairs(Q.GearBudget.Sort(all, Q.GearBudget.Cost)) do if not st.upOnly or x.gain > 0.05 and not x.worn then l[#l + 1] = x end end
      if #l > 0 then
        any = true
        c:Icon(mx, my + 1, 16, GV.KIND_ICON[k], k ~= "q" and true or nil)
        c:Text(mx + 24, my + 2, 300, L[GV.KIND_NAME[k]], 13, "accent")
        local n = min(#l, st.moreKind == k and 15 or 4)
        if #l > 4 then c:Button(w, my - 2, 0, 20, st.moreKind == k and L["Show fewer"] or L("Show more (%d)", min(#l, 15) - 4), function() st.moreKind = st.moreKind ~= k and k or nil; HB.Refresh() end, { right = true, dim = true }) end
        my = my + 24
        for i = 1, n do
          local x = l[i]
          my = my + HB.ItemRow(c, mx, my, mw, x.id, { x = x, n = i, sub = (x.need > (Q.player.level or 1) and L("level %d", x.need) .. "  -  " or "") .. GV.Where(x) }) + 5
        end
        my = my + 8
      end
      my = my + HB.DearLine(c, mx, my, mw, dear)
    end
  end
  if not any then local _, h = c:Text(mx, my, mw, HB.NothingText(), 13, "dim", { wrap = true }); my = my + h end
  return max(yy, my)
end
function HB.LevelGear(c, w, st)
  local tab = st.low or "next"
  local function go(k) return function() st.low = k; HB.canvasTop(); HB.Refresh() end end
  local x0 = c:Tabs(w, 0, { { L["Best in slot"], go("next"), tab == "next" }, { L["All Options"], go("slots"), tab == "slots" },
    { L["Level 60"], function() st.sixty = true; HB.canvasTop(); HB.Refresh() end, false, L["The lists for level 60: before raids, raids, PvP and enchants"] },
    { L["Change spec"], function() GG.picking = true; HB.Refresh() end, false, L["The spec everything here is for - click to pick another."] } })
  c:Text(0, 2, x0 - 10, L["Gearing guide"] .. ": " .. L[Q.Gear.RoleName(GG.Role())], 18, "accent")
  if tab == "slots" then return slotPage(c, w, 38, st) end
  return nextPage(c, w, 38)
end
