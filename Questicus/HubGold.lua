-- The big window's Economics page, its first two tabs (user 2026-12-26: "B & C for economy", "change name of economy tab to Economics"):
-- everything at a glance - your gold day by day, what your bags hold, prices that moved, the best ways now - and saving for something with a
-- plan of your own. Posts, crafting and the auction house: HubNews.lua. The places to farm: Grind.lua, HubFarm.lua.
local Q = Questicus
local L = Q.L
local T = Q.T
local D = Q.Data
local HB = Q.Hub
local GR = Q.Grind
local PG = Q.ProfGuide
local FP = Q.FarmPage
local NW = Q.Feeds
local E = NW.Eco
local K = T.Kit
local floor, max, min = math.floor, math.max, math.min
local ICONS = "Interface\\Icons\\"
local GREEN, RED, ORANGE, BLUE = { 0.25, 1, 0.35 }, { 1, 0.38, 0.32 }, { 1, 0.62, 0.25 }, { 0.44, 0.66, 0.85 }

-- ------------------------------------------------------------------ your gold (where it came from: Ledger.lua, HubLedger.lua)
local PU = {}
Q.Purse = PU
function PU.Now()
  local ok, m = pcall(GetMoney or function() end)
  return ok and not Q.Secret(m) and tonumber(m) or nil
end
Q:On("QC_GOLD", function() if HB.Shown("eco") then HB.Soon(0.5) end end)

-- ------------------------------------------------------------------ the ways to make gold
local cache = {}
local function kept(key, sec, fn)
  local e, now = cache[key], GetTime and GetTime() or 0
  if e and now - e[1] < sec and now >= e[1] then return e[2] end
  local v = fn()
  cache[key] = { now, v }
  return v
end
function E.Forget() cache = {} end
for _, e in ipairs({ "BAG_UPDATE_DELAYED", "QC_QUESTS_CHANGED", "QC_GRIND_LIST", "TRADE_SKILL_LIST_UPDATE" }) do Q:On(e, function() cache = {} end) end
-- (you scanned: the new prices everywhere, the watched ones written down)
Q:On("AUCTION_HOUSE_CLOSED", function()
  Q.After(1, function()
    if not (Q.char and D:Ready()) then return end
    PG.Forget(); cache = {}
    for _, id in ipairs(NW.Watch()) do local p, how = PG.Price(id); if how == "auction" then E.note(id, p) end end
    GR.stamp = nil                         -- (what the places pay: worked out again when somebody looks)
    if HB.Shown("eco") or HB.Shown("farm") then HB.Soon() end
  end)
end)
-- what your bags hold worth more in the auction house: { list, copper in all }
local function bagGain() return kept("bags", 10, function() local l, sum = NW.BagGain(); return { l, sum } end) end
local function logMoney()
  return kept("quests", 10, function()
    local sum, n = 0, 0
    for id in pairs(Q.Quests.log or {}) do local m = Q.Quests:Info(id) and Q.Quests.RewardMoney(id) or 0; if m > 0 then sum, n = sum + m, n + 1 end end
    return { sum, n }
  end)
end
-- { key, kind, icon, title, sub, text, parts = { { word, copper }, ... }, coin, vendor, auction (an hour, or once), once, word (the button), go }
function E.Ways()
  local out = {}
  local g = GR.On()
  for i, s in ipairs(GR.pool or GR.list or {}) do
    if s.mobs and not s.out and not s.many and s.pay and s.cph >= 1 then
      local on = GR.Same(g, s)
      out[#out + 1] = { key = "p" .. FP.Key(s), kind = "kill", mob = s.mobs[1][1], icon = ICONS .. "INV_Sword_04", title = FP.Name(s), sub = GR.ZoneOf(s) .. ", " .. FP.Away(s), text = L("About %d mobs at %d stops, a loop of %d yards", s.n, #s.stops, floor(s.len + 0.5)),
        coin = s.pay[1], vendor = s.pay[2], auction = s.pay[3], place = s, near = 1 - min(0.75, s.go / 3600), on = on, word = on and L["Stop"] or L["Start farming here"], go = function() if on then GR.Stop() else GR.Start(s) end end }
    end
  end
  for _, e in ipairs(NW.Feed().eco) do
    if E.farmable(e) and E.fits(e) then
      out[#out + 1] = { key = "e" .. e.id, kind = "post", area = e.area, icon = ICONS .. E.icon(e), title = e.title, sub = L["Players report"], text = e.intro, coin = (e.gold[1] + e.gold[2]) / 2 * 10000, vendor = 0, auction = 0, report = E.goldText(e.gold),
        word = L["Read the post"], go = function() local st = HB.St("eco"); st.tab, st.kind, st.id = "posts", "all", e.id; HB.canvasTop() end }
    end
  end
  -- (the way there comes off the first hour, as in the list of places)
  table.sort(out, function(a, b) local x, y = (a.coin + a.vendor + a.auction) * (a.near or 1), (b.coin + b.vendor + b.auction) * (b.near or 1); if x ~= y then return x > y end return a.key < b.key end)
  -- (the best of each kind stay: five places, three posts)
  local n, hourly = { kill = 0, post = 0 }, {}
  for _, e in ipairs(out) do n[e.kind] = n[e.kind] + 1; if n[e.kind] <= (e.kind == "kill" and 5 or 3) then hourly[#hourly + 1] = e end end
  local once = {}
  local b = bagGain()
  if #b[1] > 0 then
    once[1] = { key = "bags", kind = "sell", icon = ICONS .. "INV_Misc_Bag_08", title = L["Sell what is in your bags"], sub = #b[1] == 1 and L["1 thing worth more than a vendor pays"] or L("%d things worth more than a vendor pays", #b[1]),
      text = L["In the auction house. This is what it brings more than a vendor."], coin = 0, vendor = 0, auction = b[2], once = true, word = L["Show my list"], go = function() local st = HB.St("eco"); st.tab, st.mview, st.moff = "market", "bags", 0; HB.canvasTop() end }
  end
  local q = logMoney()
  if q[1] > 0 then
    once[#once + 1] = { key = "quests", kind = "quest", icon = "Interface\\GossipFrame\\AvailableQuestIcon", title = L["Quests with gold"], sub = q[2] == 1 and L["1 in your log"] or L("%d in your log", q[2]), text = L["Their rewards together. You do them anyway."],
      coin = q[1], vendor = 0, auction = 0, once = true, word = L["Your route"], go = function() HB.Show("route") end }
  end
  local n = 0
  for _, e in ipairs(kept("craft", 10, function() local l = E.crafts(); return l end)) do
    if n > 1 or e.gain <= 0 then break end
    -- (one you can't make again yet takes nobody's place)
    local cd = Q.DayPlan.Cooling(e.spell, e.item)
    if cd == false then n = n + 1 end
    if cd ~= true then
      local nm, icon = K.ItemLook(e.item)
      once[#once + 1] = { key = "c" .. e.spell, kind = "craft", spell = e.spell, unseen = cd == nil, line = e.line, item = e.item, yield = (NW.Yield(e.spell)), sub2 = L("%s, materials taken off", L[PG.NAME[e.line]]), icon = icon, title = nm, sub = L[PG.NAME[e.line]] .. ", " .. L["one craft"], text = L("costs %s, sells for %s", PG.Coin(e.cost) .. (e.guess and "?" or ""), PG.Coin(e.sell) .. (e.unsure and "?" or "")),
        coin = 0, vendor = 0, auction = e.gain, once = true, word = L["Crafting"], go = function() HB.St("eco").tab = "craft"; HB.canvasTop() end }
    end
  end
  table.sort(once, function(a, b2) local x, y = a.coin + a.auction, b2.coin + b2.auction; if x ~= y then return x > y end return a.key < b2.key end)
  return hourly, once
end
local function all(e) return e.coin + e.vendor + e.auction end
local function coinText(v) return GR.Coin(v) end
-- the bar in three colours
local function stack(c, x, y, w, e, most)
  c:Rect(x, y, w, 7, "bg", 1)
  local at = x
  for _, p in ipairs({ { e.coin, "gold" }, { e.vendor, "accent" }, { e.auction, BLUE } }) do
    local pw = most > 0 and floor(w * p[1] / most + 0.5) or 0
    if pw > 0 then c:Rect(at, y, min(pw, x + w - at), 7, p[2], 1); at = at + pw end
  end
end
local function key(c, x, y)
  for _, p in ipairs({ { L["more in the auction house"], BLUE }, { L["at a vendor"], "accent" }, { L["Coins"], "gold" } }) do
    local fs = c:Text(x, y, 0, p[1], 12, "dim", { right = true })
    local tw = fs:GetStringWidth() or 60
    if Q.Secret(tw) then tw = 60 end
    x = x - tw - 14
    c:Rect(x, y + 1, 9, 9, p[2], 1)
    x = x - 12
  end
end
local function doIt(e) return function() e.go(); HB.Soon() end end

-- ------------------------------------------------------------------ everything at a glance
local WEEK = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" }
local function dayName(d)
  local y, m, dd = tostring(d):match("(%d+)-(%d+)-(%d+)")
  if not y or not (time and date) then return "" end
  local t = time({ year = tonumber(y), month = tonumber(m), day = tonumber(dd), hour = 12 })
  local n = tonumber(date("%w", t))
  local g = n and type(CALENDAR_WEEKDAY_NAMES) == "table" and CALENDAR_WEEKDAY_NAMES[n + 1]
  if type(g) == "string" and not Q.Secret(g) then
    -- (the first letters of the game's own word; Chinese and Korean: its last sign says the day)
    local ch = {}
    for s in g:gmatch("[%z\1-\127\194-\244][\128-\191]*") do ch[#ch + 1] = s end
    if (g:byte(1) or 0) >= 227 then return (g:find("요일") and ch[1] or ch[#ch]) or "" end
    return (ch[1] or "") .. (ch[2] or "") .. (Q.GameLang and Q.GameLang() == "enUS" and ch[3] or "")
  end
  return n and WEEK[n + 1] or ""
end
HB.DayName = dayName
local function moves()
  local out = {}
  for _, id in ipairs(NW.Watch()) do
    local p, how = PG.Price(id)
    if how == "auction" then
      E.note(id, p)
      local ch = NW.Change(id, p)
      out[#out + 1] = { id, p, ch }
    end
  end
  table.sort(out, function(a, b) local x, y = math.abs(a[3] or 0), math.abs(b[3] or 0); if x ~= y then return x > y end return a[1] < b[1] end)
  return out
end
local function lineTile(c, x, y, w, h, title, sub, foot, rows, go)
  c:Card(x, y, w, h, { fn = go })
  c:Text(x + 13, y + 12, w * 0.55, title, 14, "accent")
  c:Text(x + w - 13, y + 13, w * 0.42, sub, 12, "dim", { right = true })
  local ry = y + 38
  for i = 1, min(4, #rows) do
    local r = rows[i]
    local nm, icon, ql, there = K.ItemLook(r[1])
    if not there then HB.loading = true end
    c:Icon(x + 13, ry, 18, icon, ql)
    c:Text(x + 38, ry + 3, w - 38 - 13 - (r[4] and 104 or 62), (r[2] or 1) > 1 and r[2] .. "x " .. nm or nm, 12, ql)
    c:Text(x + w - 13, ry + 3, 56, r[3], 12, r[5] or GREEN, { right = true })
    if r[4] then c:Text(x + w - 63, ry + 3, 52, r[4], 12, "dim", { right = true }) end
    ry = ry + 24
  end
  c:Text(x + 13, #rows == 0 and ry or y + h - 32, w - 26, foot, 12, "dim", { wrap = true, lines = 2 })
end
local function detail(c, x, y, w, e)
  local by = y + 14
  if e.mob then c:Face(x + 12, by - 2, 38, { nid = e.mob, name = D:Name("c" .. e.mob) }, {}) else c:Icon(x + 14, by, 32, e.icon, e.kind ~= "quest" or nil) end
  c:Text(x + 56, by + 1, w - 70, e.title, 14, "gold")
  c:Text(x + 56, by + 20, w - 70, e.sub, 12, "dim"); by = by + 44
  c:Text(x + 14, by, w - 28, e.report and L("%s gold/h", e.report) or coinText(all(e)), 20, "text")
  c:Text(x + w - 14, by + 6, 90, e.once and L["once"] or not e.report and L["an hour"] or "", 12, "dim", { right = true }); by = by + 30
  local _, h = c:Text(x + 14, by, w - 28, e.text or "", 12, "text", { wrap = true, lines = 4 }); by = by + h + 8
  if not e.report then
    for _, p in ipairs({ { L["Coins"], e.coin }, { L["at a vendor"], e.vendor }, { L["more in the auction house"], e.auction } }) do
      if p[2] >= 1 then c:Text(x + 14, by, w - 100, p[1], 12, "dim"); c:Text(x + w - 14, by, 90, coinText(p[2]), 12, "text", { right = true }); by = by + 19 end
    end
  end
  if e.kind == "post" then by = E.english(c, by, w - 28, x + 14) end
  by = by + 8
  if e.place then c:Button(x + 14, by, w - 28, 26, L["More info"], function() HB.Show("farm", "mobs"); local st = HB.St("farm"); st.place, st.view, st.mob = FP.Key(e.place), "info", nil; HB.canvasTop(); HB.Refresh() end); by = by + 32 end
  c:Button(x + 14, by, w - 28, 28, e.word, doIt(e), { sel = true }); by = by + 40
  c:Card(x, y, w, by - y, { under = true, line = "accent" })
  return by
end
function HB.GoldOverview(c, w, y, st)
  if st.book then return HB.GoldBook(c, w, y, st) end
  GR.Fresh()
  local hourly, all1 = E.Ways()
  -- (a craft of days nobody knows the cooldown of: not said to be "right away")
  local once = {}
  for _, e in ipairs(all1) do if not e.unseen then once[#once + 1] = e end end
  -- three tiles
  local tw = floor((w - 24) / 3)
  local H = 176
  HB.GoldTile(c, 0, y, tw, H, st)
  local b = bagGain()
  local rows = {}
  for i, e in ipairs(b[1]) do rows[i] = { e.id, e.n, "+" .. PG.Coin(e.gain) } end
  lineTile(c, tw + 12, y, tw, H, L["In your bags"], #rows > 0 and L("%s more", PG.Coin(b[2])) or "", #rows > 0 and L["Sell these in the auction house, not to a vendor."] or L["Nothing in them is worth more in the auction house, as far as you've seen prices."], rows,
    function() st.tab, st.mview, st.moff = "market", "bags", 0; HB.canvasTop(); HB.Refresh() end)
  rows = {}
  for i, m in ipairs(moves()) do local ch = m[3]; rows[i] = { m[1], 1, ch and ("%+.0f%%"):format(ch) or "", PG.Coin(m[2]), ch and ch < 0 and RED or GREEN } end
  lineTile(c, 2 * (tw + 12), y, w - 2 * (tw + 12), H, L["Prices that moved"], #rows > 0 and L["this week"] or "", #rows > 0 and L["From your own auction house scans."] or L["No prices yet: scan the auction house with EyeKneed or Auctionator."], rows,
    function() st.tab, st.mview, st.moff = "market", "watch", 0; HB.canvasTop(); HB.Refresh() end)
  y = y + H + 14
  -- the best ways, and the one you clicked
  local rw = 250
  local lw = w - rw - 12
  local cur
  for _, l in ipairs({ hourly, once }) do for _, e in ipairs(l) do if e.key == st.way then cur = e end end end
  cur = cur or hourly[1] or once[1]
  local yy = y
  local function part(title, l)
    if #l == 0 then return end
    c:Text(0, yy, lw * 0.45, title, 14, "accent")
    if l == hourly or #hourly == 0 then key(c, lw, yy + 1) end
    yy = yy + 24
    local most = 1
    for _, e in ipairs(l) do most = max(most, all(e)) end
    for _, e in ipairs(l) do
      c:Card(0, yy, lw, 40, { sel = e == cur, fn = function() st.way = e.key; HB.Refresh() end, tip = { e.title, e.sub } })
      if e.mob then c:Face(6, yy + 6, 28, { nid = e.mob, name = D:Name("c" .. e.mob) }, {}) else c:Icon(9, yy + 9, 22, e.icon, e.kind ~= "quest" or nil) end
      c:Text(41, yy + 7, lw * 0.5 - 46, e.title, 12, "gold"); c:Text(41, yy + 22, lw * 0.5 - 46, e.sub, 12, "dim")
      stack(c, floor(lw * 0.5), yy + 17, floor(lw * 0.5) - 92, e, most)
      c:Text(lw - 10, yy + 13, 78, e.report and L("%s g", e.report) or coinText(all(e)), 13, "text", { right = true })
      yy = yy + 44
    end
    yy = yy + 10
  end
  part(L["Best for you now, an hour"], hourly)
  part(L["Right away, once"], once)
  if #hourly == 0 and #once == 0 then
    local _, h = c:Text(0, yy, lw, GR.finding and L["Looking for the best places..."] or L["Nothing here right now."], 13, "dim", { wrap = true }); yy = yy + h + 10
  end
  local by = y
  if cur then by = detail(c, w - rw, y, rw, cur) + 10 end
  -- what was closed lately
  local closed
  for _, e in ipairs(NW.Feed().eco) do if e.state == "closed" and not closed then closed = e end end
  if closed then
    c:Card(w - rw, by, rw, 46, { line = RED, fill = { 0.14, 0.09, 0.08 }, tip = { closed.title }, fn = function() st.tab, st.kind, st.id = "posts", "nerf", closed.id; HB.canvasTop(); HB.Refresh() end })
    c:Text(w - rw + 14, by + 8, rw - 28, L("Closed %s:", E.day(closed.date)), 12, RED); c:Text(w - rw + 14, by + 25, rw - 28, closed.title, 12, "text")
    by = by + 54
  end
  return max(yy, by) + 4
end

-- ------------------------------------------------------------------ save for something
-- your next class skills at the trainer: { level, copper }; nil past the last ones
local classID = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11 }
local function spellName(id)
  local ok, n = pcall(C_Spell and C_Spell.GetSpellName or function() end, id)
  return ok and not Q.Secret(n) and type(n) == "string" and n ~= "" and n or nil
end
-- talents you don't have, by name: their higher ranks stand at the trainer too, but not for you
local function noTalent()
  local out = {}
  for _, t in pairs(D.db.talent or {}) do
    local first = type(t) == "table" and type(t.ranks) == "table" and t.ranks[1]
    if first and #t.ranks == 1 and not PG.Known(first) then local n = spellName(first); if n then out[n] = true end end
  end
  return out
end
local byLevel = {}
Q:On("PLAYER_LEVEL_UP", function() byLevel = {} end)
Q:On("SPELLS_CHANGED", function() byLevel = {} end)
-- { level, copper, now = you can learn them already }. What your own trainer said last comes first: it knows what you skipped, and your prices
local function skills()
  local cl, lv = Q.player.class, Q.player.level or 1
  local ch = Q.char or {}
  local at = tonumber(ch.trainCostAt)
  if at and type(ch.trainCost) == "table" then
    local due = tonumber(ch.trainNow) or 0
    for l, v in pairs(ch.trainCost) do if type(l) == "number" and l > at and l <= lv then due = due + (tonumber(v) or 0) end end
    if due > 0 then return lv, due, true end
    for l = lv + 1, 60 do local v = tonumber(ch.trainCost[l]) or 0; if v > 0 then return l, v end end
  end
  if not byLevel[cl] then
    local by, seen, not_ = {}, {}, noTalent()
    for npc, t in pairs(D.db.trainer or {}) do
      -- (only your own side's: a mage's teleports differ)
      if t.t == 0 and t.cl == classID[cl] and PG.Ours(npc) then
        for sp, s in pairs(t.s or {}) do if not seen[sp] and not not_[spellName(sp) or ""] then seen[sp] = true; local l = tonumber(s[4]) or 0; by[l] = (by[l] or 0) + (tonumber(s[1]) or 0) end end
      end
    end
    byLevel[cl] = by
  end
  for l = lv + 1, 60 do if (byLevel[cl][l] or 0) > 0 then return l, byLevel[cl][l] end end
end
-- the materials of a profession up to its next rank: { line, to, copper, guess }
-- (the next rank of a profession asks for a level, the ones everybody can learn only for the last)
local RANK_LEVEL = { [150] = 10, [225] = 20, [300] = 35 }
local EVERYBODY = { [129] = true, [185] = true, [356] = true }
local function profession()
  return kept("prof", 60, function()
    -- (your two professions before the ones everybody can learn)
    local mine = {}
    for _, p in ipairs(PG.Mine()) do if not EVERYBODY[p[1]] then mine[#mine + 1] = p end end
    for _, p in ipairs(PG.Mine()) do if EVERYBODY[p[1]] then mine[#mine + 1] = p end end
    for _, p in ipairs(mine) do
      local to = min(300, max(75, math.ceil((p[2] + 1) / 75) * 75))
      local need = to > (p[3] or 75) and (not EVERYBODY[p[1]] or to == 300) and RANK_LEVEL[to] or 0
      if not PG.IsGather(p[1]) and p[2] < 300 and (Q.player.level or 1) >= need then
        local ok, steps = pcall(PG.Route, p[1], p[2], to, PG.Method())
        if ok and type(steps) == "table" and #steps > 0 then
          local sum, guess = 0, false
          for _, m in ipairs(PG.Shopping(p[1], steps)) do
            local miss = max(0, m[2] - (m.have or 0))
            if miss > 0 then local pr, how = PG.Price(m[1]); sum = sum + pr * miss; if how == "guess" then guess = true end end
          end
          if sum > 0 then return { p[1], to, sum, guess } end
        end
      end
    end
    return false
  end)
end
function E.Goals()
  local out = {}
  local sv = type(Q.char.save) == "table" and Q.char.save or {}
  local l, m, now = skills()
  if l then out[#out + 1] = { key = "skills", icon = ICONS .. "INV_Misc_Book_11", title = now and L["Class skills you can learn"] or L["Your next class skills"], sub = now and L["At the trainer, now"] or L("At the trainer, level %d", l), cost = m,
    act = now and { L["Lead me to the trainer"], function() Q.Places.ClassTrainer() end } or nil } end
  local p = profession()
  if p then out[#out + 1] = { key = "prof", icon = ICONS .. (Q.Complete.PICT[p[1]] or "Trade_Tailoring"), title = L("%s to %d", L[PG.NAME[p[1]]], p[2]), sub = L["The materials you still need"], cost = p[3], guess = p[4],
    act = { L["Show the materials"], function() HB.Show("prof", p[1]) end } } end
  local r = Q.Riding.Next()
  if r then
    out[#out + 1] = { key = "ride", icon = ICONS .. "Ability_Mount_RidingHorse", title = r.name, sub = r.level > (Q.player.level or 1) and L("At the trainer, level %d", r.level) or L["At the trainer, now"], cost = r.cost,
      why = r.i == 2 and L("You have %s. This is the next one.", Q.Riding.Name(1)) or false, price = r.honored and L["10% off: you are Honored with your own people."] or false,
      act = r.level <= (Q.player.level or 1) and { L["Lead me to the trainer"], function() Q.Places.RidingTrainer() end } or nil }
  end
  -- (an item: at today's price)
  local own = tonumber(sv.own)
  if tonumber(sv.ownItem) then local pr, how = PG.Price(sv.ownItem); if how == "auction" and (pr or 0) > 0 then own = floor(pr) end end
  out[#out + 1] = { key = "own", icon = sv.ownItem and select(2, K.ItemLook(sv.ownItem)) or ICONS .. "INV_Misc_Coin_02", title = L["Your own goal"], sub = L["An amount, or an item"], cost = own or 0,
    act = sv.miss and { L["Take me to an auction house"], function() Q.Places.Auction() end } or sv.ownItem and _G.EyeKneed and { L["Shopping list"], function() Q.MarketPage.Shop(sv.ownItem) end, L["Puts it on EyeKneed's shopping list for the auction house. Nothing is paid yet."] } or nil }
  return out
end
local function save() if type(Q.char.save) ~= "table" then Q.char.save = {} end return Q.char.save end
-- what you typed as your own goal: a number of gold, or the name of an item (its price today in your auction house). Returns copper, item; nil: neither
function E.Wish(t)
  t = tostring(t or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if t:find("^%d") then
    -- (1,000 and 1.000 are a thousand; what follows any other point or comma are not whole gold)
    local n = t:gsub("%s", "")
    while n:find("^%d+[.,]%d%d%d%f[^%d]") do n = n:gsub("^(%d+)[.,](%d%d%d)", "%1%2") end
    local v = tonumber(n:match("^%d+"))
    return v and v > 0 and min(v, 200000) * 10000 or nil
  end
  t = t:lower()
  if #t < 3 then return nil end
  local best, bn
  local own = not Q.ENGLISH and C_Item and C_Item.GetItemNameByID
  local function try(id, n)
    local at = n:lower():find(t, 1, true)
    -- (the whole name before a part of it, the shorter one before the longer)
    if at and select(2, PG.Price(id)) == "auction" then
      local rank = (n:lower() == t and 0 or at == 1 and 100 or 200) + #n + id / 1e7
      if not bn or rank < bn then best, bn = id, rank end
    end
  end
  for id, rec in pairs(D.db.item or {}) do
    if type(rec[1]) == "string" then try(id, rec[1]) end
    -- (names in your language: only of what has a price, the game is asked for each)
    if own and select(2, PG.Price(id)) == "auction" then
      local ok, n = pcall(own, id)
      if ok and not Q.Secret(n) and type(n) == "string" then try(id, n) end
    end
  end
  if best then return floor((PG.Price(best))), best end
end
local KINDS = { { "all", "Everything" }, { "quest", "Quests" }, { "farm", "Farming" }, { "ah", "Auction house" }, { "craft", "Crafting" } }
local COLORS = { quest = "gold", ah = GREEN, craft = BLUE, farm = ORANGE }
local function face(c, x, y, s, t)
  if t.mob then c:Face(x, y, s, { nid = t.mob, name = D:Name("c" .. t.mob) }, {}) else c:Icon(x + 1, y + 1, s - 2, t.icon or ICONS .. "INV_Misc_Coin_02", t.cat ~= "quest" or t.key == "route" or nil) end
end
-- (whole silver under ten gold, whole gold over it: these are estimates)
local function about(v) v = max(0, v); return "~" .. Q.MarketPage.Money(v >= 100000 and floor(v / 10000 + 0.5) * 10000 or v >= 100 and floor(v / 100 + 0.5) * 100 or v) end
-- the time of day a stop begins
local function hour(sec) return date and date("%H:%M", floor((time and time() or 0) + sec)) or "" end
local function dateText(t)
  local d = date and date("*t", t)
  if not d then return "" end
  return HB.DayName(("%04d-%02d-%02d"):format(d.year, d.month, d.day)) .. " " .. E.day(("%04d-%02d-%02d"):format(d.year, d.month, d.day))
end

local function goalCards(c, w, y, goals, goal, sv, have)
  local gw, H = floor((w - (#goals - 1) * 8) / #goals), 88
  for i, g in ipairs(goals) do
    local x = (i - 1) * (gw + 8)
    c:Card(x, y, gw, H, { sel = g == goal, fn = function() sv.goal = g.key; HB.Refresh() end, tip = { g.title, g.sub, g.why or false, g.price or false } })
    c:Icon(x + 10, y + 11, 28, g.icon, true)
    c:Text(x + 46, y + 10, gw - 54, g.title, 13, "gold")
    c:Text(x + 46, y + 27, gw - 54, g.sub, 12, "dim")
    if g.key == "own" then
      c:Input(x + 46, y + 46, gw - 56, 20, sv.typed or g.cost > 0 and tostring(floor(g.cost / 10000)) or "", function(t)
        local v, item = E.Wish(t)
        sv.own, sv.ownItem, sv.typed = v, item, item and (K.ItemLook(item)) or v and tostring(floor(v / 10000)) or nil
        sv.miss = not v and t ~= "" and t or nil
        sv.goal = "own"; HB.Soon()
      end, { max = 60, hint = L["Gold, or an item"], tip = { L["Your own goal"], L["Type how much gold, or the name of an item: its price in your auction house becomes the goal. Then Enter."] } })
    else c:Text(x + 46, y + 48, gw - 54, PG.Coin(g.cost) .. (g.guess and "?" or ""), 15, "text") end
    c:Bar(x + 10, y + H - 13, gw - 20, g.cost > 0 and min(1, have / g.cost) or 0, 5, "gold")
  end
  return y + H + 10
end
-- what you have, what today brings, what is left for the days after
local function goalBar(c, w, y, goal, sv, have, today, mail)
  c:Text(16, y + 11, w * 0.6, goal.title, 15, "gold")
  local left = max(0, goal.cost - have)
  c:Text(w - 16, y + 12, w * 0.38, goal.cost <= 0 and (sv.miss and L["No price for that in your last scan."] or L["Type how much you want to save."]) or left <= 0 and L["You can pay it now"] or L("%s of %s", PG.Coin(have), PG.Coin(goal.cost)), 13, "text", { right = true })
  local by = y + 32
  local why = goal.why or goal.key == "own" and sv.ownItem and L["Its price at your last auction house scan."] or nil
  if goal.price then why = (why and why .. " " or "") .. goal.price end
  if why then c:Text(16, by, w - 32, why, 12, "dim"); by = by + 18 end
  c:Rect(16, by, w - 32, 14, "bg", 1)
  local x, full = 16, w - 32
  local parts = {}
  if goal.cost > 0 then
    parts[1] = { min(have, goal.cost), "gold", L("You have %s", PG.Coin(min(have, goal.cost))) }
    local t = min(left, today)
    if t > 0 then parts[#parts + 1] = { t, GREEN, L("Today's plan %s", about(t)) } end
    local p = min(left - t, mail)
    if p > 0 then parts[#parts + 1] = { p, GREEN, L("By mail, if it sells %s", about(p)), 0.4 } end
    if left - t - p > 0 then parts[#parts + 1] = { left - t - p, BLUE, L("The days after %s", about(left - t - p)), 0.35 } end
  end
  for _, p in ipairs(parts) do
    local pw = min(16 + full - x, floor(full * p[1] / goal.cost + 0.5))
    if pw > 0 then c:Rect(x, by, pw, 14, p[2], p[4] or 1); x = x + pw end
  end
  by, x = by + 21, 16
  for _, p in ipairs(parts) do
    c:Rect(x, by + 1, 9, 9, p[2], p[4] or 1)
    local fs = c:Text(x + 14, by, 0, p[3], 12, "text")
    local tw = fs:GetStringWidth() or 90
    x = x + 14 + (Q.Secret(tw) and 90 or tw) + 18
  end
  -- (what helps: the way to the trainer, the materials, the shopping list)
  if goal.act then
    local bw, b = c:Button(w - 14, by - 4, 0, 24, goal.act[1], goal.act[2], { right = true, sel = left <= 0, tip = goal.act[3] })
    if x + bw > w - 14 then by = by + 24; b:ClearAllPoints(); b:SetPoint("TOPRIGHT", c.body, "TOPLEFT", w - 14, -(by - 4)) end
  end
  by = by + ((#parts > 0 or goal.act) and 26 or 4)
  c:Card(0, y, w, by - y, { under = true })
  return by + 12
end
-- a craft of days whose cooldown nobody has seen isn't in the list: said why
local function unseen(c, lw, y, st, DP)
  if (st.dkind or "all") ~= "all" and st.dkind ~= "craft" then return y end
  for _, e in ipairs(DP.unseen) do
    local _, h = c:Text(0, y + 2, lw, L("%s: open your %s window once, then Questicus knows whether you can make it.", e[1], L[PG.NAME[e[2]] or "?"]), 12, "dim", { wrap = true })
    y = y + h + 6
  end
  return y
end
-- the things to do, on the left; returns the y under them
local function things(c, lw, y, st, DP, run)
  local tasks = DP.Tasks()
  c:Text(0, y, lw, L["Things to do for gold"], 14, "accent")
  local x = 0
  for _, k in ipairs(KINDS) do x = x + c:Button(x, y + 22, 0, 22, L[k[2]], function() st.dkind, st.doff2, st.dopen = k[1], 0, nil; HB.Refresh() end, { sel = (st.dkind or "all") == k[1] }) + 5 end
  local yy = y + 52
  local l = {}
  for _, t in ipairs(tasks) do if (st.dkind or "all") == "all" or t.cat == st.dkind then l[#l + 1] = t end end
  if #l == 0 then
    local _, h = c:Text(0, yy, lw, GR.finding and L["Looking for the best places..."] or L["Nothing here right now."], 13, "dim", { wrap = true })
    return unseen(c, lw, yy + h + 8, st, DP)
  end
  local FIT, H = 8, 44
  local top = max(0, min(#l - FIT, st.doff2 or 0))
  local rw = #l > FIT and lw - 12 or lw
  local first = yy
  for i = top + 1, min(#l, top + FIT) do
    local t = l[i]
    local on, open = DP.Has(t.key) ~= nil, st.dopen == t.key
    local extra = open and #t.steps * 17 + 6 or 0
    c:Card(0, yy, rw, H - 4 + extra, { line = open and "accent" or nil, tip = { t.title, t.sub, t.mine and L["Your own number, from your last days."] or false }, fn = function() st.dopen = not open and t.key or nil; HB.Refresh() end })
    face(c, 7, yy + 6, 28, t)
    c:Text(43, yy + 6, rw - 43 - 200, t.title, 12, "text"); c:Text(43, yy + 22, rw - 43 - 200, t.sub, 12, "dim")
    c:Text(rw - 112, yy + 6, 86, PG.Coin(t.rate or t.gold), 13, "gold", { right = true })
    c:Text(rw - 112, yy + 22, 86, t.rate and L["an hour"] or L("in %s", FP.Time(t.t)), 12, "dim", { right = true })
    c:Button(rw - 8, yy + 8, 96, 24, on and L["In your plan"] or L["Add to today"], function()
      if DP.Run() then Q:Print(L["Your day is running: press Change the plan first."]) return end
      DP.Toggle(t.key)
    end, { right = true, sel = not on and not run, dim = run ~= nil, good = on, tip = on and L["Click: take it out"] or nil })
    if open then for k, s in ipairs(t.steps) do c:Text(43, yy + 24 + k * 17, 14, k .. ".", 12, "accent"); c:Text(59, yy + 24 + k * 17, rw - 70, s, 12, "text") end end
    yy = yy + H + extra
  end
  if #l > FIT then
    local function off(v) st.doff2 = max(0, min(#l - FIT, v)); HB.Refresh() end
    c:Slide(lw - 4, first, yy - first - 4, #l, FIT, top, off); c:Wheel(0, first, lw, yy - first, function(v) off(top - v * 2) end)
  end
  return unseen(c, lw, yy, st, DP)
end
-- the plan for today, on the right; returns the y under it
local function planner(c, x, y, rw, st, DP, run, day, goal, have)
  local d = DP.Cfg()
  local ix, iw = x + 13, rw - 26
  local by = y + 11
  local done = DP.Finished()
  c:Text(ix, by + 2, iw - 90, done and L["Today is done"] or run and L("Today, step %d of %d", run.at, #run.stops) or L["Your plan for today"], 15, "gold")
  if not run then c:Button(x + rw - 12, by, 0, 22, L["Fill it for me"], function() DP.Fill() end, { right = true, tip = { L["Fill it for me"], L["Quick gold first, then the best farm for the rest of your time."] } }) end
  by = by + 31
  local rows = {}
  if not run then
    c:Text(ix, by + 3, 60, L["I have"], 12, "text")
    c:Range(ix + 62, by, iw - 62 - 70, 2, 16, function() return d.budget / 1800 end, function(v) v = floor(v + 0.5); if v * 1800 ~= DP.Cfg().budget then DP.Budget(v * 1800) end end)
    c:Text(x + rw - 13, by + 3, 66, FP.Time(d.budget), 13, "gold", { right = true })
    by = by + 26
    rows = day.rows
    c:Rect(ix, by, iw, 9, "bg", 1)
    local at, all2 = ix, max(d.budget, day.t)
    for _, r in ipairs(rows) do local pw = floor(iw * (r.go + r.n) / all2 + 0.5); pw = min(pw, ix + iw - at); if pw > 0 then c:Rect(at, by, max(1, pw - 1), 9, COLORS[r.task.cat] or "accent", 0.9); at = at + pw end end
    local over = day.t - d.budget
    local _, h = c:Text(ix, by + 14, iw, #rows == 0 and L("%s free.", FP.Time(d.budget)) or L("%s planned, with the ways there.", FP.Time(day.t)) .. " " .. (over > 60 and L("That is %s too much.", FP.Time(over)) or over < -600 and L("%s free.", FP.Time(-over)) or ""), 12, over > 60 and RED or "dim", { wrap = true })
    by = by + 14 + h + 8
    if #rows == 0 then local _, h2 = c:Text(ix, by, iw, L["Nothing planned yet: add things from the list on the left, or let Questicus fill your time."], 12, "dim", { wrap = true }); by = by + h2 + 12 end
    for i, r in ipairs(rows) do
      local k = r.task
      if r.go > 30 then c:Text(ix + 6, by, iw, r.lost and L("The way there isn't known: %s guessed", FP.Time(r.go)) or L("%s to get there", FP.Time(r.go)), 12, "dim"); by = by + 16 end
      c:Card(ix - 4, by, iw + 8, 48)
      c:Round(ix + 2, by + 6, 18, 18, "bg", 1, COLORS[k.cat]); c:Text(ix + 2, by + 9, 18, tostring(i), 12, "gold", { center = true })
      c:Text(ix + 27, by + 8, iw - 27 - 70, k.title, 12, k.gone and "dim" or "text")
      if not k.gone then c:Text(ix + iw - 2, by + 8, 68, about(r.gold), 12, k.mail and "dim" or "gold", { right = true }) end
      c:Text(ix + 27, by + 28, k.gone and 150 or 90, k.gone and L["Nothing left to do for it"] or hour(r.from + r.go) .. " - " .. hour(r.from + r.go + r.n), 12, "dim")
      local bx = ix + iw + 1
      local function small(t, fn, tip, dim) bx = bx - c:Button(bx, by + 25, 19, 18, t, fn, { right = true, dim = dim, tip = tip }) - 3 end
      small("x", function() DP.Toggle(k.key) end, L["Take it out"], true)
      small("v", function() DP.Move(r.i, 1) end, L["Later"], i == #rows)
      small("^", function() DP.Move(r.i, -1) end, L["Earlier"], i == 1)
      if not k.once then
        small("+", function() DP.Len(r.i, DP.STEP) end, L["15 minutes more"])
        c:Text(bx - 1, by + 28, 56, FP.Time(r.len), 12, "text", { right = true }); bx = bx - 60
        small("-", function() DP.Len(r.i, -DP.STEP) end, L["15 minutes less"])
      end
      by = by + 53
    end
  else
    for i, s in ipairs(run.stops) do
      local past, now = i < run.at, i == run.at
      local steps = now and s.steps or {}
      local h = 28 + #steps * 17 + (now and 32 or 0) + (now and not s.once and 16 or 0)
      c:Card(ix - 4, by, iw + 8, h, { line = now and "accent" or nil })
      if past then c:Tick(ix + 3, by + 7, not s.skipped, 14) else c:Round(ix + 2, by + 5, 18, 18, "bg", 1, COLORS[s.cat]); c:Text(ix + 2, by + 8, 18, tostring(i), 12, "gold", { center = true }) end
      c:Text(ix + 27, by + 8, iw - 27 - 78, s.title, 12, past and "dim" or now and "gold" or "text")
      local got = now and DP.Got() or past and tonumber(run.got[i]) or nil
      c:Text(ix + iw - 2, by + 8, 76, past and s.skipped and L["skipped"] or s.mail and (past and L["by mail"] or about(s.gold)) or got and (past or got > 0) and "+" .. PG.Coin(got) or about(s.gold), 12, (past or got and got > 0) and not s.skipped and GREEN or "text", { right = true })
      local sy = by + 27
      if now and not s.once then
        c:Text(ix + 27, sy, iw - 27, run.there and L("%s of %s", FP.Time(run.secs or 0), FP.Time(s.n)) or L["The time counts from when you're there."], 12, "dim"); sy = sy + 16
      end
      for k, t in ipairs(steps) do
        local ok = k < (run.sub or 1) or run.due and k <= (run.sub or 1)
        c:Tick(ix + 27, sy, ok, 13); c:Text(ix + 46, sy + 1, iw - 48, t, 12, ok and "dim" or k == (run.sub or 1) and "text" or "dim"); sy = sy + 17
      end
      if now then
        local half = floor((iw - 27 - 12) / 2)
        c:Button(ix + 27, sy + 3, half, 22, run.due and L["On to the next"] or L["Done, next"], function() DP.Next() end, { sel = run.due == true })
        c:Button(ix + 33 + half, sy + 3, half, 22, L["Lead me again"], function() DP.Again() end)
      end
      by = by + h + 5
    end
  end
  -- what it comes to
  c:Rect(ix, by + 3, iw, 1, "line"); by = by + 11
  local got, plan, rest, hand, mail = DP.Sum()
  if not run then rest, mail = day.gold, day.mail end
  local then_ = have + hand + rest
  local q = floor(iw / 3)
  for i, e in ipairs({ { run and L["Came in"] or L["Today brings"], run and "+" .. PG.Coin(got) or about(day.gold), GREEN }, { L["An hour"], day.t > 0 and about(day.gold / day.t * 3600) or "-", "text" }, { L["You have then"], about(then_), "gold" } }) do
    c:Text(ix + (i - 1) * q, by, q - 4, e[1], 12, "dim"); c:Text(ix + (i - 1) * q, by + 15, q - 2, e[2], 14, e[3])
  end
  by = by + 36
  if mail > 0 then local _, h = c:Text(ix, by, iw, L("And about %s by mail later, if it sells.", about(mail):sub(2)), 12, "dim", { wrap = true }); by = by + h + 4 end
  by = by + 4
  c:Rect(ix, by, iw, 1, "line"); by = by + 9
  c:Text(ix, by + 4, iw - 130, L["Days I play in a week"], 12, "dim")
  local bx = x + rw - 12
  for i = #DP.WEEK, 1, -1 do local n = DP.WEEK[i]; bx = bx - c:Button(bx, by, 26, 20, tostring(n), function() DP.Cfg().week = n; HB.Refresh() end, { right = true, sel = d.week == n }) - 4 end
  by = by + 28
  local left = max(0, goal.cost - then_)
  local n, words, color, hint = nil, nil, "text", nil
  if goal.cost <= 0 then words, color = L["Type how much you want to save."], "dim"
  elseif left <= 0 then words, color = have >= goal.cost and L["You can pay it now"] or L["You reach it today."], GREEN
  else
    -- (what is on its way by mail is there by then)
    left = max(1, left - mail)
    n = DP.Days(day, left, d.budget)
    if not n or n > 2000 then words, color, hint = L["No day in sight yet."], RED, #day.rows > 0 and L["What is in your plan comes only once. Add some farming to see how long it takes."] or nil
    else
      words = n == 1 and L("1 more day like this: %s.", dateText(DP.Date(1))) or L("About %d more days like this: %s.", n, dateText(DP.Date(n)))
      local m2 = DP.Days(day, left, d.budget + 3600)
      hint = (m2 and m2 < n and (n - m2 == 1 and L["One more hour a day: 1 day less."] or L("One more hour a day: %d days less.", n - m2)) .. " " or "") .. L["What comes only once counts only today."]
    end
  end
  if run and run.at > 1 and plan > 0 then hint = got < plan * 0.95 and L("So far %s less than planned. Your own numbers count from now on.", PG.Coin(plan - got)) or got > plan * 1.05 and L("So far %s more than planned.", PG.Coin(got - plan)) or L["You are right on plan."] end
  local _, h = c:Text(ix, by, iw, words, 13, color, { wrap = true }); by = by + h + 4
  if hint then _, h = c:Text(ix, by, iw, hint, 12, "dim", { wrap = true }); by = by + h + 4 end
  by = by + 6
  if not run then
    if #day.rows > 0 then
      -- (something else leads you: said before it ends)
      if st.dsure and not DP.Other() then st.dsure = nil end
      if st.dsure then local _, h2 = c:Text(ix, by, iw, L["This takes the place of what leads you now (your pause, dungeon mode, farming ...). When the plan ends, that is back."], 12, "gold", { wrap = true }); by = by + h2 + 6 end
      c:Button(ix, by, iw, 30, st.dsure and L["Yes, start"] or L["Start: EverArrow leads me through"], function()
        if DP.Other() and not st.dsure then st.dsure = true; HB.Refresh() return end
        st.dsure = nil
        DP.Start()
      end, { sel = true }); by = by + 38
    end
  else
    c:Button(ix, by, iw, 26, done and L["Make a new plan"] or L["Change the plan"], function() DP.Stop() end, { sel = done, tip = not done and { L["Change the plan"], L["Ends the run through your day. What came in stays counted."] } or nil }); by = by + 34
  end
  c:Card(x, y, rw, by - y + 2, { under = true, line = "accent" })
  return by + 8
end
-- the one you save for; none picked yet: the first one you can't pay -> goal, all of them
function E.Goal()
  local goals, have = E.Goals(), PU.Now() or 0
  local goal = goals[1]
  for i = #goals, 1, -1 do if goals[i].key ~= "own" and goals[i].cost > have then goal = goals[i] end end
  for _, g in ipairs(goals) do if g.key == save().goal then goal = g end end
  return goal, goals
end
function HB.GoldSave(c, w, y, st)
  GR.Fresh()
  local DP = Q.DayPlan
  local sv = save()
  local goal, goals = E.Goal()
  local have = PU.Now() or 0
  local run = DP.Run()
  local day = DP.Day(run and run.stops and (function() local l = {}; for i, s in ipairs(run.stops) do l[i] = { key = s.key, len = not s.once and s.n or nil, save = s.rate and { title = s.title, cat = s.cat, rate = s.rate, p = s.p, steps = s.steps } or nil } end return l end)() or nil)
  y = goalCards(c, w, y, goals, goal, sv, have)
  local _, _, rest, hand, mail = DP.Sum()
  y = goalBar(c, w, y, goal, sv, have, run and rest + hand or day.gold, run and mail or day.mail)
  local rw = 306
  local a = things(c, w - rw - 14, y, st, DP, run)
  local b = planner(c, w - rw, y, rw, st, DP, run, day, goal, have)
  return max(a, b)
end
