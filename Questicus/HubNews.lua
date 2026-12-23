-- The big window's Economy and Blue notes (user 2026-12-22: "an economics section, that provides up to date wow forever guides
-- to making gold, that stay up to date automatically ... and a blue notes section that stays up to date automatically with
-- blizzard blue posts"; "I want the economy page to also have post like the blue posts included, mage dungeon farms, skip
-- runs, unorthodox methods of gold making, and including news to changes in the economy ... and things that got nerf / hot fixed").
-- The posts come from Feed.lua (made by tools/feed.py) or, when it's newer, from ForeverDB, which goes out every day: an
-- addon can't go online itself. Prices are your own auction house's (EyeKneed, Auctionator), never somebody else's.
local Q = Questicus
local L = Q.L
local T = Q.T
local D = Q.Data
local HB = Q.Hub
local GG = Q.GearGuide
local GR = Q.Grind
local PG = Q.ProfGuide
local K = T.Kit
local NW = {}
Q.Feeds = NW
local floor, max, min, ceil = math.floor, math.max, math.min, math.ceil
local ICONS = "Interface\\Icons\\"
local GREEN, RED, ORANGE = { 0.25, 1, 0.35 }, { 1, 0.38, 0.32 }, { 1, 0.62, 0.25 }

-- ------------------------------------------------------------------ the posts
-- (from ForeverDB: only what has the right shape, and only plain text)
-- (cut at a whole letter: a piece of a UTF-8 one shows as a box)
local function plain(s, most)
  if type(s) ~= "string" then return nil end
  s = s:gsub("[|%c]", "")
  most = most or 260
  if #s <= most then return s end
  while most > 0 and (s:byte(most + 1) or 0) >= 128 and s:byte(most + 1) < 192 do most = most - 1 end
  return s:sub(1, most)
end
local function list(t, f, most)
  local out = {}
  for _, x in ipairs(type(t) == "table" and t or {}) do
    if #out >= (most or 24) then break end
    local v = f(x)
    if v then out[#out + 1] = v end
  end
  return out
end
local SECTIONS = { "Classes", "Dungeons and raids", "Quests and items", "Economy", "World" }
local SECTION = {}
for _, s in ipairs(SECTIONS) do SECTION[s] = true end
local function clean(f)
  local function base(e)
    if type(e) ~= "table" or type(e.id) ~= "string" or not plain(e.title) or type(e.date) ~= "string" then return nil end
    return { id = e.id, date = e.date, title = plain(e.title, 60), kind = plain(e.kind) or "", url = type(e.url) == "string" and e.url:match("^https://[%w%._/%%~+-]+$") or nil }
  end
  local function who(o, e) o.c, o.p = plain(e.c), tonumber(e.p); return o end
  local r = { date = plain(f.date) or "" }
  r.blue = list(f.blue, function(e)
    local o = base(e)
    if not o then return nil end
    o.lines = list(e.lines, function(l) return type(l) == "table" and plain(l.t) and who({ s = SECTION[l.s] and l.s or "World", t = plain(l.t), a = tonumber(l.a), low = l.low }, l) or nil end)
    return o
  end)
  r.eco = list(f.eco, function(e)
    local o = base(e)
    if not o then return nil end
    o.state, o.intro, o.run, o.risk, o.lv, o.area = plain(e.state) or "works", plain(e.intro) or "", plain(e.run), plain(e.risk), tonumber(e.lv), tonumber(e.area)
    o.steps, o.need, o.instead = list(e.steps, plain), list(e.need, plain), list(e.instead, plain)
    local a, b = type(e.gold) == "table" and tonumber(e.gold[1]), type(e.gold) == "table" and tonumber(e.gold[2])
    if a and b and a > 0 and a <= b and b < 1000 then o.gold = { a, b } end
    return who(o, e)
  end)
  return r
end
local feed
function NW.Feed()
  if feed then return feed end
  local own, db = Q.FEED, D.db and D.db.feed
  local best = own
  -- (a real day, not one years ahead; on the same day the one that goes out every day)
  local top = date and time and date("%Y-%m-%d", time() + 2 * 86400) or "2099-12-31"
  if type(db) == "table" and type(db.date) == "string" and db.date:match("^20%d%d%-[01]%d%-[0-3]%d$") and db.date <= top and (not own or db.date >= own.date) then best = db end
  local ok, r = pcall(clean, best or {})
  r = ok and r or { date = "", blue = {}, eco = {} }
  if D.db then feed = r end
  return r
end
function NW.Forget() feed = nil end
-- does it concern you: your class, one of your professions; nil = nobody in particular
function NW.Mine(e)
  if e.low and (Q.player.level or 1) >= 60 then return false end          -- (for lower levels only)
  if e.c then
    for c in e.c:gmatch("%a+") do if c == Q.player.class then return true end end
    return false
  end
  if e.p then
    local s = Q.Quests.Skills and Q.Quests.Skills() or {}
    return s[e.p] ~= nil
  end
  return nil
end
local function blueMine(b)
  local n = {}
  for _, l in ipairs(b.lines) do if NW.Mine(l) then n[#n + 1] = l end end
  return n
end
-- the ones that came since you last looked
function NW.New()
  local n = {}
  for _, b in ipairs(NW.Feed().blue) do if NW.IsNew(b) then n[#n + 1] = b end end
  return n
end
function NW.IsNew(b) local s = HB.Cfg().blueSeen; return not (type(s) == "table" and s[b.id]) end
function NW.Seen()
  local s, l = {}, NW.Feed().blue
  if #l == 0 then return end
  for _, b in ipairs(l) do s[b.id] = true end
  HB.Cfg().blueSeen = s
end
local MONTHS = { "Jan %d", "Feb %d", "Mar %d", "Apr %d", "May %d", "Jun %d", "Jul %d", "Aug %d", "Sep %d", "Oct %d", "Nov %d", "Dec %d" }
local function day(d)
  local y, m, dd = tostring(d):match("^(%d+)-(%d+)-(%d+)$")
  if not y then return "" end
  if date and d == date("%Y-%m-%d") then return L["Today"] end
  return L(MONTHS[tonumber(m)] or "%d", tonumber(dd))
end
local function english(c, y, w) if not D.ENGLISH or (Q.Lang and Q.Lang() ~= "enUS") then c:Text(0, y, w, L["These posts are in English."], 12, "dim"); return y + 20 end return y end

-- ------------------------------------------------------------------ on the Today page
function HB.BlueStrip(c, y, w)
  local new = HB.Cfg().noBlue ~= true and NW.New() or {}
  if #new == 0 then return y end
  local mine = 0
  for _, b in ipairs(new) do if #blueMine(b) > 0 then mine = mine + 1 end end
  c:Card(0, y, w, 46, { fn = function() HB.Show("blue") end })
  c:Icon(12, y + 8, 30, ICONS .. "INV_Letter_15", true)
  c:Text(54, y + 8, w - 150, #new == 1 and L["1 new blue note"] or L("%d new blue notes", #new), 13, "accent")
  c:Text(54, y + 26, w - 150, new[1].title .. (mine > 0 and "  -  " .. L["something in them is for you"] or ""), 12, "dim")
  c:Button(w - 12, y + 11, 0, 24, L["Read"], function() HB.Show("blue") end, { right = true })
  return y + 54
end

-- ------------------------------------------------------------------ Blue notes
local BLUE_ICON = { hotfix = "INV_Misc_Gear_02", class = "INV_Misc_Book_08", raid = "INV_Misc_Head_Dragon_01", item = "INV_Chest_Plate16", release = "INV_Misc_Bell_01", issue = "INV_Misc_Bomb_05" }
local BLUE_NAME = { hotfix = "Hotfix", class = "Class changes", raid = "Raids", item = "Items", release = "Release", issue = "Known issue" }
local BTABS = { { "all", "All" }, { "you", "For you" }, { "hotfix", "Hotfixes" }, { "class", "Class changes" }, { "raid", "Raids" } }
local function bullet(c, x, y, w, t, color)
  c:Text(x, y, 10, "-", 12, "dim")
  local _, h = c:Text(x + 14, y, w - 14, t, 12, color or "text", { wrap = true })
  return h + 6
end
local function hasSection(b, s) for _, l in ipairs(b.lines) do if l.s == s then return true end end return false end
HB.Page({ key = "blue", title = "Blue notes", icon = ICONS .. "INV_Letter_15", order = 90, leave = function()
  NW.Seen()
end, draw = function(c, w)
  local st, f = HB.St("blue"), NW.Feed()
  local tab = st.tab or "all"
  local tabs = {}
  for i, t in ipairs(BTABS) do tabs[i] = { L[t[2]], function() st.tab, st.id = t[1], nil; HB.canvasTop(); HB.Refresh() end, tab == t[1] } end
  c:Tabs(w, 0, tabs)
  local y = c:Head(L["Blue notes"], L("What Blizzard posts about WoW: Forever, in short. Up to %s.", day(f.date)), w)
  y = english(c, y, w)
  local l = {}
  for _, b in ipairs(f.blue) do
    if tab == "all" or tab == "you" and #blueMine(b) > 0 or tab == "hotfix" and b.kind == "hotfix" or tab == "class" and (b.kind == "class" or hasSection(b, "Classes"))
      or tab == "raid" and (b.kind == "raid" or hasSection(b, "Dungeons and raids")) then l[#l + 1] = b end
  end
  if #l == 0 then c:Text(0, y, w, L["Nothing here right now."], 13, "dim"); return y + 24 end
  local cur = l[1]
  for _, b in ipairs(l) do if b.id == st.id then cur = b end end
  local lw, yy = 262, y
  for _, b in ipairs(l) do
    local mine = #blueMine(b) > 0
    c:Card(0, yy, lw, 46, { sel = b == cur, fn = function() st.id = b.id; HB.canvasTop(); HB.Refresh() end, tip = { b.title } })
    c:Icon(8, yy + 8, 30, ICONS .. (BLUE_ICON[b.kind] or "INV_Letter_15"), true)
    c:Text(48, yy + 8, lw - 104, b.title, 12, "text")
    c:Text(lw - 9, yy + 8, 48, day(b.date), 12, "dim", { right = true })
    c:Text(48, yy + 25, 110, L[BLUE_NAME[b.kind] or "Hotfix"], 12, { 0.3, 0.7, 1 })
    c:Text(lw - 9, yy + 25, 92, NW.IsNew(b) and L["new"] or mine and L["affects you"] or "", 12, NW.IsNew(b) and "accent" or GREEN, { right = true })
    yy = yy + 50
  end
  local x, dw = lw + 12, w - lw - 12
  -- (the card is as tall as what's on it: measured first by drawing the text, the card goes under it)
  local by = y + 14
  c:Icon(x + 14, by, 36, ICONS .. (BLUE_ICON[cur.kind] or "INV_Letter_15"), true)
  c:Text(x + 62, by + 1, dw - 170, cur.title, 16, { 0.3, 0.7, 1 })
  c:Text(x + 62, by + 21, dw - 170, day(cur.date) .. ". " .. L["In short - the link has all of it."], 12, "dim")
  if cur.url then c:Button(x + dw - 14, by + 6, 0, 24, L["Copy link"], function() Q.CopyBox(cur.title, cur.url) end, { right = true }) end
  by = by + 50
  local mine = blueMine(cur)
  if #mine > 0 then
    local y0 = by
    by = by + 10
    c:Text(x + 28, by, dw - 56, L["For you"], 13, GREEN); by = by + 21
    for _, ln in ipairs(mine) do by = by + bullet(c, x + 28, by, dw - 56, ln.t) end
    c:Card(x + 14, y0, dw - 28, by - y0 + 4, { line = GREEN, fill = { 0.05, 0.16, 0.07 } })
    by = by + 16
  end
  for _, s in ipairs(SECTIONS) do
    local n = 0
    for _, ln in ipairs(cur.lines) do
      if ln.s == s and not NW.Mine(ln) then
        if n == 0 then c:Text(x + 16, by, dw - 32, L[s], 13, { 0.3, 0.7, 1 }); by = by + 21 end
        n = n + 1
        by = by + bullet(c, x + 16, by, dw - 32, ln.t)
      end
    end
    if n > 0 then by = by + 5 end
  end
  c:Card(x, y, dw, by - y + 6, { under = true })
  return max(yy, by + 10)
end })

-- ------------------------------------------------------------------ Economy
local ECO_ICON = { nerf = "Spell_Fire_Fireball02", hotfix = "INV_Misc_Gear_02", news = "INV_Misc_Herb_BlackLotus", class = "INV_Misc_Bone_HumanSkull_01", skip = "INV_Hammer_19", unusual = "INV_Misc_Coin_02" }
local ECO_NAME = { nerf = "Nerf", hotfix = "Hotfix", news = "Economy news", class = "Class farm", skip = "Skip run", unusual = "Unusual way" }
local STATE = { works = { "works", GREEN }, better = { "better now", GREEN }, changed = { "changed", ORANGE }, closed = { "closed", RED }, falls = { "prices fall", ORANGE } }
local PTABS = { { "all", "All" }, { "you", "Fits me" }, { "nerf", "Nerfs and hotfixes" }, { "news", "Economy news" }, { "class", "Class farms" }, { "skip", "Skip runs" }, { "unusual", "Unusual ways" } }
local function fits(e)
  local m = NW.Mine(e)
  return m ~= false and (not e.lv or (Q.player.level or 1) >= e.lv - 2)
end
local function farmable(e) return e.gold ~= nil and (e.state == "works" or e.state == "better" or e.state == "changed") end
local function goldText(g) return g[1] == g[2] and tostring(g[1]) or L("%d to %d", g[1], g[2]) end
-- a post as a card; returns its bottom
local function post(c, x, y, w, e)
  local by = y + 14
  local s = STATE[e.state] or STATE.works
  c:Icon(x + 14, by, 36, ICONS .. (ECO_ICON[e.kind] or "INV_Misc_Coin_02"), true)
  c:Text(x + 62, by + 1, w - 170, e.title, 16, "gold")
  c:Text(x + 62, by + 21, w - 170, L[ECO_NAME[e.kind] or "Unusual way"] .. ", " .. day(e.date) .. "  " .. Q.Color(("%02x%02x%02x"):format(floor(s[2][1] * 255), floor(s[2][2] * 255), floor(s[2][3] * 255)), L[s[1]]), 12, "dim")
  if e.url then c:Button(x + w - 14, by + 6, 0, 24, L["Copy link"], function() Q.CopyBox(e.title, e.url) end, { right = true }) end
  by = by + 50
  if e.gold or e.run then
    local bx = x + 14
    local function box(name, val)
      c:Card(bx, by, 122, 42)
      c:Text(bx + 10, by + 6, 104, name, 12, "dim"); c:Text(bx + 10, by + 22, 104, val, 13, "text")
      bx = bx + 128
    end
    if e.gold then box(L["Players report"], L("%s gold/h", goldText(e.gold))) end
    if e.run then box(L["One run"], e.run) end
    if e.lv then box(L["Level"], tostring(e.lv)) end
    by = by + 54
  end
  local _, h = c:Text(x + 16, by, w - 32, e.intro, 13, e.state == "closed" and RED or "text", { wrap = true })
  by = by + h + 12
  for i, t in ipairs(e.steps) do
    c:Text(x + 16, by, 18, i .. ".", 12, "dim")
    local _, sh = c:Text(x + 36, by, w - 54, t, 12, "text", { wrap = true })
    by = by + sh + 7
  end
  if #e.need > 0 then
    c:Text(x + 16, by + 4, w - 32, L["You need"], 13, "accent"); by = by + 25
    for _, t in ipairs(e.need) do by = by + bullet(c, x + 16, by, w - 32, t) end
  end
  if e.risk then
    local _, rh = c:Text(x + 28, by + 12, w - 56, L["Risk"] .. ": " .. e.risk .. " " .. L["This post says so when a hotfix touches it."], 12, "text", { wrap = true })
    c:Card(x + 14, by + 4, w - 28, rh + 16, { line = ORANGE, fill = { 0.17, 0.1, 0.05 } })
    by = by + rh + 28
  end
  if #e.instead > 0 then
    c:Text(x + 16, by + 4, w - 32, L["Do this instead"], 13, GREEN); by = by + 26
    for _, id in ipairs(e.instead) do
      for _, o in ipairs(NW.Feed().eco) do
        if o.id == id then
          c:Card(x + 14, by, w - 28, 32, { fn = function() local st = HB.St("eco"); st.tab, st.kind, st.id = "posts", "all", id; HB.canvasTop(); HB.Refresh() end })
          c:Text(x + 26, by + 9, w - 180, o.title, 12, "gold")
          if o.gold then c:Text(x + w - 26, by + 9, 130, L("%s gold/h", goldText(o.gold)), 12, "text", { right = true }) end
          by = by + 38
        end
      end
    end
  end
  if e.area and D:Dungeon(e.area) and e.state ~= "closed" then
    local dn = D:Dungeon(e.area)[1]
    local bw = c:Button(x + 14, by + 4, 0, 26, L["Lead me there"], function() HB.LeadTo(e.area, dn) end)
    c:Button(x + 20 + bw, by + 4, 0, 26, L["Its bosses and loot"], function() HB.Show("dungeons", { area = e.area }) end)
    by = by + 38
  end
  c:Card(x, y, w, by - y + 8, { under = true })
  return by + 12
end
local function postRow(c, x, y, w, e, on, fn)
  local s = STATE[e.state] or STATE.works
  c:Card(x, y, w, 46, { sel = on, fn = fn, tip = { e.title } })
  c:Icon(x + 8, y + 8, 30, ICONS .. (ECO_ICON[e.kind] or "INV_Misc_Coin_02"), true)
  c:Text(x + 48, y + 8, w - 104, e.title, 12, "text")
  c:Text(x + w - 9, y + 8, 48, day(e.date), 12, "dim", { right = true })
  c:Text(x + 48, y + 25, w - 140, L[ECO_NAME[e.kind] or "Unusual way"], 12, { 0.3, 0.7, 1 })
  c:Text(x + w - 9, y + 25, 84, L[s[1]], 12, s[2], { right = true })
  return y + 50
end
local function postsTab(c, w, y, st)
  local kind = st.kind or "all"
  local x = 0
  for _, t in ipairs(PTABS) do 
    local bw, b = c:Button(x, y, 0, 22, L[t[2]], function() st.kind, st.id = t[1], nil; HB.canvasTop(); HB.Refresh() end, { sel = kind == t[1] })
    -- (long languages: on to a second line)
    if x > 0 and x + bw > w then x, y = 0, y + 26; b:ClearAllPoints(); b:SetPoint("TOPLEFT", c.body, "TOPLEFT", 0, -y) end
    x = x + bw + 5
  end
  y = english(c, y + 32, w)
  local l = {}
  for _, e in ipairs(NW.Feed().eco) do
    if kind == "all" or kind == "you" and fits(e) or e.kind == kind or kind == "nerf" and e.kind == "hotfix" then l[#l + 1] = e end
  end
  if #l == 0 then c:Text(0, y, w, L["Nothing here right now."], 13, "dim"); return y + 24 end
  local cur = l[1]
  for _, e in ipairs(l) do if e.id == st.id then cur = e end end
  local yy = y
  for _, e in ipairs(l) do yy = postRow(c, 0, yy, 262, e, e == cur, function() st.id = e.id; HB.canvasTop(); HB.Refresh() end) end
  return max(yy, post(c, 274, y, w - 274, cur))
end
-- Best now: posts with a number that fit you, and the places Questicus works out itself, best first
local function bestTab(c, w, y, st)
  local l = {}
  for _, e in ipairs(NW.Feed().eco) do
    if farmable(e) and (st.every or fits(e)) then l[#l + 1] = { e = e, key = e.id, g = (e.gold[1] + e.gold[2]) / 2, title = e.title, sub = L["Players report"] .. ", " .. L[ECO_NAME[e.kind] or "Unusual way"] } end
  end
  if GR.list == nil and not GR.finding then GR.Search() end
  for _, s in ipairs(GR.list or {}) do
    if #l < 40 then
      local names = {}
      for k = 1, min(2, #s.mobs) do names[k] = D:Name("c" .. s.mobs[k][1]) end
      l[#l + 1] = { s = s, key = "g" .. s.i .. ":" .. floor(s.x) .. ":" .. floor(s.y), g = s.cph / 10000, title = table.concat(names, ", "), sub = GR.ZoneOf(s) .. ", " .. L["worked out, at vendor prices"] }
    end
  end
  table.sort(l, function(a, b) if a.g ~= b.g then return a.g > b.g end return a.key < b.key end)
  local bw = c:Button(0, y, 0, 22, L["Fits me"], function() st.every = nil; HB.Refresh() end, { sel = not st.every })
  c:Button(bw + 5, y, 0, 22, L["All classes"], function() st.every = true; HB.Refresh() end, { sel = st.every })
  y = english(c, y + 32, w)
  if #l == 0 then c:Text(0, y, w, GR.finding and L["Looking for the best places..."] or L["Nothing here right now."], 13, "dim"); return y + 24 end
  local cur = l[1]
  for _, r in ipairs(l) do if r.key == st.best then cur = r end end
  local lw, yy = 330, y
  for i = 1, min(#l, 14) do
    local r = l[i]
    c:Card(0, yy, lw, 46, { sel = r == cur, fn = function() st.best = r.key; HB.canvasTop(); HB.Refresh() end, tip = { r.title } })
    c:Icon(8, yy + 8, 30, ICONS .. (r.e and ECO_ICON[r.e.kind] or "INV_Sword_04"), true)
    c:Text(48, yy + 8, lw - 118, r.title, 12, "gold")
    c:Text(48, yy + 25, lw - 118, r.sub, 12, "dim")
    c:Text(lw - 10, yy + 8, 62, r.e and goldText(r.e.gold) or ("%.0f"):format(r.g), 14, "text", { right = true })
    c:Text(lw - 10, yy + 26, 62, L["gold/h"], 12, "dim", { right = true })
    yy = yy + 50
  end
  local x, dw = lw + 12, w - lw - 12
  local by
  if cur.e then by = post(c, x, y, dw, cur.e)
  else
    local s, g = cur.s, GR.On()
    local on = GR.Same(g, s)
    by = y + 14
    c:Icon(x + 14, by, 36, ICONS .. "INV_Sword_04", true)
    c:Text(x + 62, by + 1, dw - 76, cur.title, 16, "gold")
    c:Text(x + 62, by + 21, dw - 76, GR.ZoneOf(s) .. ", " .. (s.lo == s.hi and L("Level %s", s.lo) or L("Level %d-%d", s.lo, s.hi)), 12, "dim"); by = by + 52
    by = by + bullet(c, x + 16, by, dw - 32, L("About %d mobs at %d stops, a loop of %d yards", s.n, #s.stops, floor(s.len + 0.5)))
    by = by + bullet(c, x + 16, by, dw - 32, L("About %s an hour, killing at your usual speed", GR.Coin(s.cph)))
    by = by + bullet(c, x + 16, by, dw - 32, L["Coins and what a vendor pays. Cloth, elements and greens can bring more in the auction house."])
    if s.danger > 0 then by = by + bullet(c, x + 16, by, dw - 32, L("Careful: %d elites, much higher mobs or enemy guards close by", s.danger), ORANGE) end
    c:Button(x + 14, by + 4, 0, 26, on and L["Stop grinding"] or L["Start: lead me"], function() if on then GR.Stop() else GR.Start(s) end HB.Soon() end, { sel = on }); by = by + 38
    c:Card(x, y, dw, by - y + 6, { under = true }); by = by + 10
  end
  -- what was closed lately
  local closed
  for _, e in ipairs(NW.Feed().eco) do if e.state == "closed" and not closed then closed = e end end
  yy = max(yy, by) + 4
  if closed then
    c:Card(0, yy, w, 40, { fn = function() st.tab, st.kind, st.id = "posts", "nerf", closed.id; HB.canvasTop(); HB.Refresh() end })
    c:Text(14, yy + 13, w - 28, Q.Color("ff6152", L("Closed %s:", day(closed.date))) .. " " .. closed.title, 12, "text")
    yy = yy + 46
  end
  return yy
end
-- Crafting: what you can make, sold in the auction house, less its materials
-- how many one craft makes, as the game says (at least)
local yields = {}
function NW.Yield(spell)
  if yields[spell] then return yields[spell] end
  local f = C_TradeSkillUI and C_TradeSkillUI.GetRecipeSchematic
  local ok, s = pcall(f or function() end, spell, false)
  local n = ok and type(s) == "table" and s.quantityMin
  n = n and not Q.Secret(n) and tonumber(n)
  if n then yields[spell] = max(1, n) end
  return yields[spell] or 1, yields[spell] == nil
end
local function crafts()
  local out, any = {}, false
  local mine = {}
  for _, p in ipairs(PG.Mine()) do mine[p[1]] = p[2] end
  for spell, r in pairs(D.db.recipe or {}) do
    if type(r) == "table" and mine[r.s] and r.m and type(r.re) == "table" and next(r.re) and PG.Known(spell) then
      local p, how = PG.Price(r.m)
      if how == "auction" then
        any = true
        local cost, guess = 0, false
        for it, n in pairs(r.re) do local q, h = PG.Price(it); cost = cost + q * n; if h == "guess" then guess = true end end
        -- (some make several at once; the auction house keeps 5%)
        local n, unsure = NW.Yield(spell)
        local sell = p * 0.95 * n
        out[#out + 1] = { spell = spell, item = r.m, line = r.s, cost = cost, sell = sell, guess = guess, unsure = unsure, gain = sell - cost, r = r }
      end
    end
  end
  table.sort(out, function(a, b) if a.gain ~= b.gain then return a.gain > b.gain end return a.spell < b.spell end)
  return out, any
end
local function craftTab(c, w, y)
  local l, any = crafts()
  local _, h = c:Text(0, y, w, any and L["What you can make now, at the last auction prices you saw, less the materials and the auction house's 5%. ? = a material without a price yet."]
    or L["No prices yet: open your profession window once, and scan the auction house with EyeKneed or Auctionator."], 12, "dim", { wrap = true })
  y = y + h + 10
  for i = 1, min(#l, 30) do
    local e = l[i]
    local nm, icon, q, there = K.ItemLook(e.item)
    if not there then HB.loading = true end
    local good = e.gain > 0
    c:Card(0, y, w, 46, { item = e.item })
    c:Icon(10, y + 7, 32, icon, q)
    c:Text(52, y + 8, 270, nm, 13, q)
    c:Text(52, y + 26, 270, L[PG.NAME[e.line]], 12, "dim")
    c:Text(328, y + 15, 262, L("costs %s, sells for %s", PG.Coin(e.cost) .. (e.guess and "?" or ""), PG.Coin(e.sell) .. (e.unsure and "?" or "")), 12, "text")
    c:Text(w - 130, y + 15, 90, (good and "+" or "-") .. PG.Coin(math.abs(e.gain)), 13, good and GREEN or RED, { right = true })
    c:Button(w - 10, y + 11, 0, 24, L["Materials"], function() local b = HB.ListNow(); if GG.Shop(e.item, e.spell, nm) then HB.ShowList(b, HB.MatsOf(e.spell), nm) end HB.Soon() end, { right = true, tip = L["Puts them on EyeKneed's shopping list"] })
    y = y + 50
  end
  return y
end
-- Auction house: the things you watch, the price now and how it moved; what your bags hold worth more there
NW.WATCH = { 7080, 7082, 7076, 12363, 13463, 13468, 14047, 8170, 15417, 12360 }
local function hist()
  local h = HB.Cfg()
  h.hist = type(h.hist) == "table" and h.hist or {}
  return h.hist
end
local function today() return floor(((GetServerTime and GetServerTime()) or (time and time()) or 0) / 86400) end
function NW.Watch() local h = HB.Cfg(); return type(h.watch) == "table" and h.watch or NW.WATCH end
-- one price a day, 30 days back. Only when it's another than the last: the auction addons don't say how old theirs is, so the
-- same one again may be no new look at all
local function note(item, price)
  local h = hist()
  h[item] = type(h[item]) == "table" and h[item] or {}
  local l, d = h[item], today()
  local last = l[#l]
  if last and last[1] == d then last[2] = price elseif not last or last[2] ~= price then l[#l + 1] = { d, price } end
  while #l > 1 and l[2][1] < d - 30 do table.remove(l, 1) end
  return l
end
local function setWatch(item, on)
  local h, l = HB.Cfg(), {}
  for _, id in ipairs(NW.Watch()) do if id ~= item then l[#l + 1] = id end end
  if on then table.insert(l, 1, item) end
  h.watch = l
  if not on then hist()[item] = nil end
end
local function bags()
  local out, seen = {}, {}
  local C = C_Container
  if not (C and C.GetContainerNumSlots and C.GetContainerItemInfo) then return out end
  for b = 0, 5 do
    local ok, n = pcall(C.GetContainerNumSlots, b)
    for s = 1, ok and not Q.Secret(n) and tonumber(n) or 0 do
      local ok2, i = pcall(C.GetContainerItemInfo, b, s)
      if ok2 and type(i) == "table" and i.itemID and not i.isBound and not Q.Secret(i.itemID) then
        local e = seen[i.itemID]
        if not e then e = { id = i.itemID, n = 0 }; seen[i.itemID] = e; out[#out + 1] = e end
        e.n = e.n + (not Q.Secret(i.stackCount) and tonumber(i.stackCount) or 1)
      end
    end
  end
  return out
end
local function marketTab(c, w, y)
  local lw = w - 292
  c:Card(0, y, lw, 28, { fill = "bg" })
  c:Text(12, y + 8, 200, L["Item"], 12, "dim"); c:Text(lw - 190, y + 8, 90, L["Price"], 12, "dim", { right = true }); c:Text(lw - 100, y + 8, 80, L["Change"], 12, "dim", { right = true })
  local yy, any = y + 32, false
  for _, id in ipairs(NW.Watch()) do
    local nm, icon, q, there = K.ItemLook(id)
    if not there then HB.loading = true end
    local p, how = PG.Price(id)
    local l = how == "auction" and note(id, p) or type(hist()[id]) == "table" and hist()[id] or {}
    if how == "auction" then any = true end
    c:Card(0, yy, lw, 34, { item = id })
    c:Icon(8, yy + 6, 22, icon, q)
    c:Text(40, yy + 10, lw - 330, nm, 12, q)
    c:Text(lw - 190, yy + 10, 90, how == "auction" and PG.Coin(p) or "-", 12, "text", { right = true })
    -- the line of its prices, and the change since the oldest one of the last week
    local first, lo, hi = nil, nil, nil
    for k, e in ipairs(l) do
      if k > #l - 10 then lo, hi = min(lo or e[2], e[2]), max(hi or e[2], e[2]) end
      if not first or e[1] <= today() - 7 then first = e end          -- (what it was a week ago)
    end
    if #l > 1 then
      local px, py
      local n = min(#l, 10)
      for k = 1, n do
        local e = l[#l - n + k]
        local a, b = lw - 180 + (k - 1) * 40 / max(1, n - 1), yy + 25 - ((hi and lo and hi > lo) and max(0, min(1, (e[2] - lo) / (hi - lo))) or 0.5) * 16
        if px then c:Line(px, py, a, b, l[#l][2] >= l[#l - n + 1][2] and GREEN or RED, 1, 1.5) end
        px, py = a, b
      end
    end
    local ch = first and how == "auction" and first[2] > 0 and first[1] < today() and (p / first[2] - 1) * 100
    c:Text(lw - 60, yy + 10, 60, ch and ("%+.0f%%"):format(ch) or "", 12, ch and ch >= 0 and GREEN or RED, { right = true })
    c:Button(lw - 6, yy + 6, 24, 22, "x", function() setWatch(id, false); HB.Refresh() end, { right = true, tip = L["Stop watching it"], dim = true })
    yy = yy + 38
  end
  local _, h = c:Text(0, yy + 4, lw, any and L["Your own auction house, as you last saw it (EyeKneed or Auctionator). The change is over the last week."]
    or L["No prices yet: scan the auction house with EyeKneed or Auctionator."], 12, "dim", { wrap = true })
  yy = yy + h + 14
  -- your bags
  local x, rw = w - 280, 280
  local l, sum = {}, 0
  for _, e in ipairs(bags()) do
    local p, how = PG.Price(e.id)
    local sell = D.db.iprice and D.db.iprice[e.id] and tonumber(D.db.iprice[e.id][2]) or 0
    if how == "auction" and p * 0.95 > sell * 1.2 then e.gain = (p * 0.95 - sell) * e.n; e.p = p; l[#l + 1] = e; sum = sum + e.gain end
  end
  table.sort(l, function(a, b) if a.gain ~= b.gain then return a.gain > b.gain end return a.id < b.id end)
  local n = min(10, #l)
  local by = y + 12
  c:Text(x + 12, by, rw - 24, L["In your bags"], 13, "accent"); by = by + 22
  local _, bh = c:Text(x + 12, by, rw - 24, #l > 0 and L("Worth %s more in the auction house than at a vendor.", PG.Coin(sum)) or L["Nothing in them is worth more in the auction house, as far as you've seen prices."], 12, "dim", { wrap = true })
  by = by + bh + 8
  for i = 1, n do
    local e = l[i]
    local nm, icon, q = K.ItemLook(e.id)
    c:Card(x + 5, by, rw - 10, 30, { flat = true, item = e.id, fn = function() setWatch(e.id, true); HB.Refresh() end, tip = { L["Click: watch its price"] } })
    c:Icon(x + 12, by + 5, 20, icon, q)
    c:Text(x + 40, by + 9, rw - 130, (e.n > 1 and e.n .. "x " or "") .. nm, 12, q)
    c:Text(x + rw - 12, by + 9, 80, "+" .. PG.Coin(e.gain), 12, GREEN, { right = true })
    by = by + 32
  end
  c:Card(x, y, rw, by - y + 8, { under = true })
  return max(yy, by + 14)
end
local ETABS = { { "best", "Best now" }, { "posts", "Posts" }, { "craft", "Crafting" }, { "market", "Auction house" } }
HB.Page({ key = "eco", order = 6.5, title = "Economy", icon = ICONS .. "INV_Misc_Coin_02", enter = function() PG.Forget() end, draw = function(c, w)
  local st = HB.St("eco")
  local tab = st.tab or "best"
  local tabs = {}
  for i, t in ipairs(ETABS) do tabs[i] = { L[t[2]], function() PG.Forget(); st.tab, st.id = t[1], nil; HB.canvasTop(); HB.Refresh() end, tab == t[1] } end
  c:Tabs(w, 0, tabs)
  local y = c:Head(L["Economy"], (tab == "market" or tab == "craft") and L["Prices: your own auction house."] or L("Ways to make gold. Posts up to %s.", day(NW.Feed().date)), w)
  if tab == "posts" then return postsTab(c, w, y, st) elseif tab == "craft" then return craftTab(c, w, y) elseif tab == "market" then return marketTab(c, w, y) end
  return bestTab(c, w, y, st)
end })
-- (you scanned: the new prices)
Q:On("AUCTION_HOUSE_CLOSED", function() Q.After(1, function() if HB.Shown("eco") then PG.Forget(); HB.Soon() end end) end)
