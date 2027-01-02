-- Questicus route planner.
-- Simulates the next stretch of questing from the live state (position, level, quest log) and
-- picks, step by step, the action with the most value per second of travel + work:
--   accept a quest, do objectives (bundled with every other quest whose objectives are in the same
--   area), turn in, or buy a gear upgrade from a vendor on the way.
-- Value = estimated XP (+ kill XP) weighted by the survey answers, plus gear upgrades, reputation
-- and completionist bonuses. Because each step is re-planned from the real state, the route keeps
-- itself up to date: the moment you accept, finish or turn in something, the guide moves on.
local Q = Questicus
local L = Q.L
local P = {}
Q.Planner = P
local D, QS, G = Q.Data, Q.Quests, Q.Gear

P.MAX_STEPS = 60
local WALK, MOUNT = 7, 11.2          -- yards per second
local CROSS = 2400                    -- seconds for a boat / zeppelin trip to another continent (and back)
local BUNDLE = 220                    -- objective areas this close are done together
local NEAR = 30                       -- talking to someone this close counts as "here"
local DVALUE = 1000                  -- dungeon mode: every quest of the dungeon is worth the same

-- uiMaps of zones WoW Forever added (Mount Hyjal, Zephras Isle, Riverglades)
P.FOREVER_MAPS = { [2482] = true, [2521] = true, [2548] = true }

-- per-build memo: values that don't change while one route is being worked out (cleared at the
-- start of every Build; outside a build nothing is cached)
local B
-- route building can run in slices (a few ms per frame) so a replan never freezes the game
local SLICE = 6
local function now() return debugprofilestop and debugprofilestop() or 0 end
local function maybeYield()
  if P.co and coroutine.running() == P.co and now() - (P.sliceStart or 0) > SLICE then coroutine.yield() end
end
P.MaybeYield = maybeYield
local function memo(tbl, key, f, ...)
  if not B then return f(...) end
  local t = B[tbl]
  if not t then t = {}; B[tbl] = t end
  local v = t[key]
  if v == nil then v = f(...); t[key] = v == nil and false or v end
  if v == false then return nil end
  return v
end
P.memo = memo

-- (tables in a fixed order: Data.lua)
local ordered = D.Ordered

-- yards per second: what you really move at once learned (moving time only, Learn.lua), else the
-- usual run / mount speed
local function rawSpeed(mounted)
  local L = Q.Learn
  return (L and L:Speed(mounted)) or (mounted and MOUNT or WALK)
end
local function speed(level)
  local mounted = (level or 1) >= 40
  return memo("speed", mounted, rawSpeed, mounted)
end
P.Speed = speed

-- yards on foot between two spots of one continent: round zone borders (mountains, walls, sea)
local function footYd(a, b)
  local d = D.Dist(a, b)
  return math.max(d, D.WalkDist(a, b), d + (D.BorderExtra and D.BorderExtra(a, b) or 0))
end
P.FootYd = footYd

local function travel(a, b, level)
  if not a or not b then return CROSS end
  local sp = speed(level)
  if a.i ~= b.i then
    -- another continent: the boat / zeppelin there (remembered per build: it's asked a lot)
    local row = B and B.cross and B.cross[a]
    local v = row and row[b]
    if v then return v end
    local x = Q.Flight and Q.Flight.Cross and Q.Flight:Cross(a, b, sp, P.dset ~= nil)
    v = x and x.t or CROSS
    if B then
      B.cross = B.cross or {}
      B.cross[a] = B.cross[a] or {}
      B.cross[a][b] = v
    end
    return v
  end
  -- zone borders (mountains, walls, sea) between the two: the way round them (ForeverDB zbord)
  local walk = footYd(a, b) / sp
  -- a flight is faster for the long legs (Flight.lua: known flight masters only)
  if walk > 60 and Q.Flight then
    local leg = Q.Flight:Leg(a, b, sp, P.dset ~= nil)
    if leg then return leg.t end
  end
  return walk
end

-- ------------------------------------------------------------------ the nearest one
-- user 2026-12-25: "make sure this isn't happening for anything else in the addon ... users rely on this information to be accurate". Everything
-- that leads you to "the nearest" of something asks here. Where you are: in a dungeon its entrance, and while the game doesn't tell the last
-- place it told
function P.From()
  local here = D:PlayerPos() or D.lastPos
  local area = here and D.INSTANCE_AREA and D.INSTANCE_AREA[here.i]
  local e = area and (D:Entrance(area) or {})[1]
  if e and e.i then return { i = e.i, x = e.x, y = e.y } end
  -- (a raid, a battleground: where you were before)
  return here and not D.Open(here) and D.lastPos or here
end
-- of a list of { p = point, ... }: the one you get to first, and in how many seconds
local TRY = 8
function P.NearestOfList(l, from)
  from = from or P.From()
  if #l == 0 then return nil end
  if not from then return l[1], 0 end
  local F = Q.Flight
  local near, far = {}, {}
  for i, e in ipairs(l) do
    local t = e.p.i == from.i and near or far
    t[#t + 1] = { e = e, d = F and F.Rough and F:Rough(from, e.p) or D.Dist(from, e.p), n = i }
  end
  local function by(a, b) if a.d ~= b.d then return a.d < b.d end return a.n < b.n end
  table.sort(near, by); table.sort(far, by)
  local best, bt
  local lv = Q.player.level
  for i = 1, math.min(TRY, #near) do
    local t = travel(from, near[i].e.p, lv)
    if not bt or t < bt then best, bt = near[i].e, t end
  end
  -- (a ship alone takes longer than a short walk: not looked at then)
  if not bt or bt > 200 then
    for i = 1, math.min(TRY, #far) do
      local t = travel(from, far[i].e.p, lv)
      if not bt or t < bt then best, bt = far[i].e, t end
    end
  end
  return best, bt
end
-- the nearest of some points; ok(point): only these
function P.NearestPoint(points, ok, from)
  local l = {}
  for _, p in ipairs(points or {}) do if p.i and p.x and (not ok or ok(p)) then l[#l + 1] = { p = p } end end
  local e, t = P.NearestOfList(l, from)
  return e and e.p, t
end
-- the nearest of some creatures / objects ("c123", "o123"): its spot, who, seconds
function P.Outside(p) return (p.i == 0 or p.i == 1) and not p.dungeon end
function P.NearestOf(keys, ok, from)
  local l = {}
  for _, k in ipairs(keys or {}) do
    for _, p in ipairs(D:Points(k) or {}) do if p.i and p.x and (not ok or ok(p)) then l[#l + 1] = { p = p, k = k } end end
  end
  local e, t = P.NearestOfList(l, from)
  return e and e.p, e and e.k, t
end

-- ------------------------------------------------------------------ objective times
-- How many of a thing an objective needs: the live quest log, what was seen before (any character),
-- else a typical number.
local DEFAULT_N = { kill = 8, loot = 6, use = 3, buy = 1, explore = 1 }
function P.Count(id, name, kind, key)
  local e = QS.log[id]
  local en = key and D:EName(key)
  local ln = key and D:LocalName(key)
  for _, o in ipairs(e and e.objectives or {}) do
    local txt = type(o.text) == "string" and not Q.Secret(o.text) and o.text:lower()
    if txt and o.numRequired and o.numRequired > 0 then
      for _, n in ipairs({ name, en, ln }) do
        if n and n ~= "" and txt:find(n:lower(), 1, true) then return o.numRequired end
      end
    end
  end
  local seen = QuesticusCollect and QuesticusCollect.qn and QuesticusCollect.qn[id]
  if seen and (en or name) and seen[en or name] then return seen[en or name] end
  if seen and name and seen[name] then return seen[name] end
  return DEFAULT_N[kind] or 1
end

-- seconds for one objective line (frac = share still to do), at player level lv
function P.LineTime(m, l, lv, frac)
  frac = frac or 1
  local L = Q.Learn
  local n = (l.n or 1) * frac
  local t
  if l.kind == "kill" or (l.kind == "loot" and l.mob) then
    local ttk = L and L:TTK((l.mlvl or lv) - lv) or 12
    if m.elite then ttk = ttk * 3 end
    local gap = L and L:Gap() or 14
    local kills = l.kind == "kill" and n or (n / math.max(0.12, l.chance or 0.35))
    t = kills * (ttk + gap)
    -- more kills than there are spawns: waiting for respawns (the respawn time measured live, Spots.lua)
    local key = l.kind == "kill" and l.key or (l.srcs and l.srcs[1]) or l.from
    if key and Q.Spots and Q.Spots.Respawn then
      if l.spawnN == nil then
        local c = 0
        for _, k in ipairs(l.kind == "kill" and { l.key } or (l.srcs or { key })) do c = c + #(D:Points(k) or {}) end
        l.spawnN = c
      end
      local sn = l.spawnN
      if sn > 0 and kills > sn then
        local rounds = math.ceil(kills / sn) - 1
        local wait = Q.Spots.Respawn(key) - sn * (ttk + gap)
        if wait > 0 then t = t + rounds * wait end
      end
    end
    t = math.min(1200, t)
  elseif l.kind == "loot" then
    t = math.min(600, n * 20)              -- objects / containers
  elseif l.kind == "buy" then t = 15
  elseif l.kind == "use" then t = n * 20
  elseif l.kind == "explore" then t = 10
  else t = 30 end
  return t
end
function P.LineKills(l, lv, frac)
  local n = (l.n or 1) * (frac or 1)
  if l.kind == "kill" then return n * QS.KillXP(l.mlvl or lv, lv) end
  if l.kind == "loot" and l.mob then
    return math.min(n / math.max(0.12, l.chance or 0.35), 30) * QS.KillXP(l.mlvl or lv, lv)
  end
  return 0
end
-- the whole quest: learned (time really spent on it, Learn.lua) or estimated
local questTime
function P.QuestTime(id, m, lv)
  return memo("qtime", id * 100 + (lv or 0), questTime, id, m, lv)
end
function questTime(id, m, lv)
  local t = m.extraT or 0
  for _, l in ipairs(m.lines or {}) do t = t + P.LineTime(m, l, lv) end
  if m.dungeon then t = math.max(t, 1500) end
  return t
end
function P.QuestKills(m, lv)
  local k = 0
  for _, l in ipairs(m.lines or {}) do k = k + P.LineKills(l, lv) end
  if m.dungeon then k = k + 30 * QS.KillXP(m.info.level, lv) end
  return k
end
-- ------------------------------------------------------------------ quest log objectives <-> lines
-- Which objective in your quest log is which line of the quest. By name: the English name from
-- ForeverDB, or the name in the client's language (German, French ...: D:LocalName). What's still
-- unmatched is paired by kind (monster - kill, item - loot / buy, object - use) in order, so a
-- quest in a language whose names aren't known yet is still followed.
-- Returns byLine[li] = objective, byObj[oi] = li.
local TYPE_KIND = { monster = { kill = true }, item = { loot = true, buy = true }, object = { use = true } }
-- Several things of one name, each opened with a key of its own and named in the log after who is held there: which belongs to which. (user 2027-01-01,
-- The Rescue: "I already rescued krusk and it is still directing me to it, when it should direct me to drull, I have the key": Tog'thar was free and
-- his key used up, so the route went for that key again.) [quest] = { { the thing, who is there, its key }, ... }. Jailor Eston has Drull's key;
-- where they stand: ForeverDB's spots of the two and of their chains, 1 - 2 yards apart. No other quest of ForeverDB has more than one key like this
P.LOCKED = { [498] = { { "o1721", "c2239", 3467 }, { "o1722", "c2238", 3499 } } }
local matchCache = setmetatable({}, { __mode = "k" })
function P.MatchObjectives(id, m, e)
  e = e or QS.log[id]
  local objs = e and e.objectives
  if not (objs and m and m.lines) then return {}, {} end
  local c = matchCache[objs]
  if c and c.m == m then return c.byLine, c.byObj end
  local byLine, byObj = {}, {}
  local function names(l)
    local t = {}
    if l.name then t[#t + 1] = l.name:lower() end
    if l.key then
      local en = D:EName(l.key); if en then t[#t + 1] = en:lower() end
      local ln = D:LocalName(l.key); if ln then t[#t + 1] = ln:lower() end
    end
    if l.who then
      local en = D:EName(l.who); if en then t[#t + 1] = en:lower() end
      local ln = D:LocalName(l.who); if ln then t[#t + 1] = ln:lower() end
    end
    return t
  end
  for oi, o in ipairs(objs) do
    local txt = type(o.text) == "string" and not Q.Secret(o.text) and o.text:lower() or ""
    for li, l in ipairs(m.lines) do
      if not byLine[li] and not l.part then
        for _, n in ipairs(names(l)) do
          if n ~= "" and txt:find(n, 1, true) then byLine[li], byObj[oi] = o, li; break end
        end
        if byObj[oi] then break end
      end
    end
  end
  -- not matched by name (another language, names not known yet): by kind, in order
  for oi, o in ipairs(objs) do
    if not byObj[oi] then
      local want = TYPE_KIND[o.type or ""]
      for li, l in ipairs(m.lines) do
        if not byLine[li] and not l.part and (not want or want[l.kind]) then
          byLine[li], byObj[oi] = o, li
          break
        end
      end
    end
  end
  matchCache[objs] = { m = m, byLine = byLine, byObj = byObj }
  return byLine, byObj
end

-- A "mob" nobody sees: the game counts a place with it ("Credit": Valuable Vantages' three peaks; Southshore Stink Bomb Counter; Mapping the Way
-- Forward's have no name at all). You can't target it, and its name says nothing. (user 2027-01-01, on the peak: "button to use quest item here
-- isn't popping up")
function P.Unseen(key)
  if type(key) ~= "string" or not key:find("^c%d+$") then return false end
  local n = D:EName(key)
  if not n then return true end
  for _, w in ipairs({ "Credit", "Counter", "Trigger", "Marker", "Bunny" }) do if n:find(w, 1, true) then return true end end
  return false
end
-- what to call that line: for one of those the quest log's own words ("Western vial placed"), nil when it has none
function P.LineName(id, m, li)
  local l = m and m.lines and m.lines[li]
  if not l then return nil end
  if not P.Unseen(l.key) then return l.name end
  local o = P.MatchObjectives(id, m)[li]
  local t = o and o.text
  if type(t) ~= "string" or Q.Secret(t) then return nil end
  t = t:gsub("^%s*%d+%s*/%s*%d+%s*", ""):gsub("%s*%d+%s*/%s*%d+%s*$", ""):gsub("：$", ""):gsub("%s*:$", "")
  return t ~= "" and t or nil
end

-- what's left of a quest in your log: [line] = share still to do (0 = the quest's general spots)
-- A quest's spot 0 (qx 23: a target the quest log doesn't list) that is where its parts (qx 21) are handed
-- out, not where they're used (user 2026-12-15, Tools of the Trade: "only has step to grab tools from box,
-- after that you must go to ambermill and pick a box"; the tools are in the box by Estelle Gendry, the
-- outfitter): every spot 0 is a qx 23 target within P.ZERO_PARTS_NEAR of the quest giver, and an objective
-- with spots of its own, further than that from spot 0, waits for the parts (the Ambermill Strongbox). Spot 0 is then done once you carry
-- the parts, like the part lines themselves. (Targets out in the world are where the parts are used -
-- altars, pedestals, the mob you put them on - and stay open until the quest is done.)
P.ZERO_PARTS_NEAR = 300
function P.ZeroIsParts(m, x)
  local zero = m.lp and m.lp[0]
  if not (zero and zero[1] and x and x[23] and not x[22]) or m.dungeon then return false end
  local g = m.givers[1]
  if not g then return false end
  local refs = {}
  for _, r in ipairs(x[23]) do refs[r] = true end
  for _, p in ipairs(zero) do
    if not (p.key and refs[p.key] and p.i == g.i and D.Dist(p, g) <= P.ZERO_PARTS_NEAR) then return false end
  end
  -- (the objective that waits for the parts is done somewhere else: one done right at spot 0 means spot 0 is
  -- where the parts are used - The Binding: the Summoning Circle, the incubus appears on it)
  local function away(c)
    if not c then return false end
    for _, p in ipairs(zero) do
      if p.i == c.i and D.Dist(p, c) <= P.ZERO_PARTS_NEAR then return false end
    end
    return true
  end
  -- (and every part comes from there or from a shop: a part dropped by mobs out in the world isn't handed out
  -- at spot 0, so spot 0 can't stand for it - review #289)
  local parts, waits = false, false
  for li, l in ipairs(m.lines) do
    if l.part then
      parts = true
      if not (l.vendor or not (m.lp[li] and m.lp[li][1]) or not away(m.lc[li])) then return false end
    elseif l.after and m.lp[li] and m.lp[li][1] and away(m.lc[li]) then waits = true end
  end
  return parts and waits
end
-- a part line still open (open = OpenLines' / the route sim's open lines of the quest)
function P.PartsOpen(m, open)
  for li, l in ipairs(m.lines) do if l.part and open[li] then return true end end
  return false
end
-- the route sim did `lines` of a quest whose spot 0 hands out its parts: spot 0 done = the parts got;
-- every part got = nothing more to fetch at spot 0
function P.ZeroPartsDone(m, open, lines)
  local zero = false
  for _, li in ipairs(lines) do if li == 0 then zero = true end end
  if zero then
    for li, l in ipairs(m.lines) do if l.part then open[li] = nil end end
  elseif not P.PartsOpen(m, open) then
    open[0] = nil
  end
end

-- a line's spots without small groups cut off from the rest (bug job T-0032, Shadow Magic: 3 old server spots of the
-- Blackrock Shadowcasters at Render's Rock, ~900 yd from their camp of 23 - the arrow took the player to the cave,
-- where none spawn). Spots chain into groups through neighbours within P.OUTLIER_LINK yd; with a biggest group of at
-- least P.OUTLIER_MAIN places, a group of at most P.OUTLIER_SMALL places and under a quarter of the biggest is left
-- out - unless it holds the only spots of one of the line's sources (a second stone, another dropper). Places =
-- distinct positions (the same spot listed under several mobs counts once). Mobs spread along a valley or a road
-- chain into one group and stay; a second camp of its own stays too. Runs on the whole list, before thinning.
P.OUTLIER_MAIN, P.OUTLIER_LINK, P.OUTLIER_SMALL = 8, 400, 3
function P.DropOutliers(pts)
  local n = #pts
  -- (a huge list - thousands of spots: left as it is, no hitch while building)
  if n < P.OUTLIER_MAIN or n > 1500 then return pts end
  local root = {}
  for a = 1, n do root[a] = a end
  local function find(a) while root[a] ~= a do root[a] = root[root[a]]; a = root[a] end return a end
  local L2 = P.OUTLIER_LINK * P.OUTLIER_LINK
  for a = 1, n - 1 do
    D.Pause()
    local p = pts[a]
    local pi, px, py = p.i, p.x, p.y
    for b = a + 1, n do
      local q = pts[b]
      if q.i == pi then
        local dx, dy = q.x - px, q.y - py
        if dx * dx + dy * dy <= L2 then
          local ra, rb = find(a), find(b)
          if ra ~= rb then root[ra] = rb end
        end
      end
    end
  end
  -- places per group (positions rounded to 5 yd), and which groups hold each source's spots
  local places, seen, groupsOf = {}, {}, {}
  for a = 1, n do
    local r, p = find(a), pts[a]
    local pk = r .. ":" .. math.floor(p.x / 5 + 0.5) .. ":" .. math.floor(p.y / 5 + 0.5)
    if not seen[pk] then seen[pk] = true; places[r] = (places[r] or 0) + 1 end
    local k = p.key or "?"
    groupsOf[k] = groupsOf[k] or {}
    groupsOf[k][r] = true
  end
  local big = 0
  for _, c in pairs(places) do if c > big then big = c end end
  if big < P.OUTLIER_MAIN then return pts end
  local drop = {}
  for r, c in pairs(places) do if c <= P.OUTLIER_SMALL and c < big / 4 then drop[r] = true end end
  -- (a source whose only spots are in dropped groups: keep those groups)
  for _, gs in pairs(groupsOf) do
    local elsewhere = false
    for r in pairs(gs) do if not drop[r] then elsewhere = true end end
    if not elsewhere then for r in pairs(gs) do drop[r] = nil end end
  end
  if not next(drop) then return pts end
  local keep = {}
  for a = 1, n do if not drop[find(a)] then keep[#keep + 1] = pts[a] end end
  return keep
end

-- an item lying on the ground under its own name (bug job T-0031, The Twilight Mystery: "Says the drop from dust
-- swarmer. Killed a bunch but they actually are a ground spawn" - ForeverDB lists Dust Stormers / Whirling Invaders /
-- Desert Rumblers AND the Twilight Tablet Fragment objects, all at a placeholder 100 %). An object named exactly like the
-- item (not a herb / ore / fishing node, with spots) at a rate no lower than the best mob drop's: the mob drops at that
-- same rate are left out. Vendors and mobs at a higher rate stay.
function P.ItemOnGround(it, srcs)
  if #srcs < 2 then return srcs end
  local iname = D:EName("i" .. it)
  if not iname then return srcs end
  local gnode = D.db and D.db.gnode
  local objRate
  for _, s in ipairs(srcs) do
    local k = s.key
    if type(k) == "string" and k:sub(1, 1) == "o" and (s.chance or 0) > 0 and D:EName(k) == iname
      and not (gnode and gnode[tonumber(k:sub(2))]) and (D:Points(k) or {})[1] then
      if not objRate or s.chance > objRate then objRate = s.chance end
    end
  end
  if not objRate then return srcs end
  local mobTop = 0
  for _, s in ipairs(srcs) do
    if type(s.key) == "string" and s.key:sub(1, 1) == "c" and not s.vendor and (s.chance or 0) > mobTop then mobTop = s.chance end
  end
  if objRate < mobTop then return srcs end
  local out, cut = {}, false
  for _, s in ipairs(srcs) do
    local mob = type(s.key) == "string" and s.key:sub(1, 1) == "c" and not s.vendor
    if mob and math.abs((s.chance or 0) - objRate) < 0.001 then cut = true else out[#out + 1] = s end
  end
  if not cut then return srcs end
  -- (best first: the object, not a mob left at a lower rate)
  table.sort(out, function(a, b)
    if a.chance ~= b.chance then return a.chance > b.chance end
    return a.key < b.key
  end)
  return out
end

-- sources of an item for a quest out in the world: one only inside a dungeon is left out when a real source is
-- outside - a vendor, or drops at least half as likely as the best with 3 or more spots out there between them
-- (bug job T-0029: Treats for Greatfather Winter got its Ice Cold Milk from the Goblin Craftsmen in the Deadmines (a
-- 50 % drop) - and the dungeon spot made the quest a Deadmines run - with innkeepers all over selling it. An unknown
-- rate (0) doesn't count, and neither does one rare or raid boss: Show Me the Money!'s coin drops from every
-- Stratholme boss and from Azuregos, all at 0; Bonescythe Digs' bracers from Lord Darkscythe, one spot)
function P.OutdoorSources(srcs)
  if #srcs < 2 then return srcs end
  local top = 0
  for _, s in ipairs(srcs) do if (s.chance or 0) > top then top = s.chance end end
  local shop, outPts, inside = false, 0, {}
  for _, s in ipairs(srcs) do
    local pts = D:Points(s.key) or {}
    if pts[1] then
      local n = 0
      for _, p in ipairs(pts) do if not p.dungeon then n = n + 1 end end
      if n > 0 then
        if s.vendor then shop = true
        elseif top > 0 and (s.chance or 0) >= top * 0.5 then outPts = outPts + n end
      else
        inside[s] = true
      end
    end
  end
  if not ((shop or outPts >= 3) and next(inside)) then return srcs end
  local out = {}
  for _, s in ipairs(srcs) do if not inside[s] then out[#out + 1] = s end end
  return out
end

-- (inside: the run guide wants each line of a dungeon quest, not the run as one)
function P.OpenLines(id, m, keepWaiting, inside)
  local e = QS.log[id]
  local open = {}
  if e and e.complete then return open end
  local matched, remainOf = {}, {}
  if e and e.objectives and #e.objectives > 0 then
    local byLine = P.MatchObjectives(id, m, e)
    for li, o in pairs(byLine) do
      matched[li] = true
      if not o.finished then
        local txt = type(o.text) == "string" and not Q.Secret(o.text) and o.text or ""
        local have, need = o.numFulfilled, o.numRequired
        if not need then have, need = txt:match("(%d+)%s*/%s*(%d+)") ; have, need = tonumber(have), tonumber(need) end
        open[li] = (need and need > 0 and have) and math.max(0.1, (need - have) / need) or 1
        if need and have then remainOf[li] = need - have end
      end
    end
  end
  for li, l in ipairs(m.lines) do
    if not matched[li] and not l.part then open[li] = 1 end   -- not in the log (yet) / can't tell: still to do
  end
  -- parts: still needed while the objective they make isn't done and you don't carry enough of them
  for li, l in ipairs(m.lines) do
    if l.part then
      local objLi
      for lj, lo in ipairs(m.lines) do if lo.key == "i" .. tostring(l.forItem) or l.opens and lo.key == l.opens then objLi = lj end end
      local objOpen = (objLi == nil) or open[objLi]
      local carry = P.ItemCount(l.part)
      local need = objLi and remainOf[objLi] or 1
      if objOpen and carry < math.max(1, need) then open[li] = 1 end
    end
  end
  -- objectives made from parts wait until you have them (not shown, pinned or marked yet). The route's own
  -- simulation keeps them (keepWaiting: groupsOf holds them back while a part is open), so the quest isn't
  -- "done" once the parts are in your bags (Proving Allegiance: the Candle of Beckoning, THEN Lillith Nefara)
  if not keepWaiting then
    for li, l in ipairs(m.lines) do
      if l.after and open[li] then
        for _, pl in ipairs(l.after) do if open[pl] then open[li] = nil; break end end
      end
    end
  end
  -- (spot 0 where the parts are handed out: only while you still need a part)
  if m.lp and m.lp[0] and not (m.zeroParts and not P.PartsOpen(m, open)) then open[0] = 1 end
  -- a dungeon quest is one run: everything still open is done inside, in one go
  if m.dungeon and not inside then return next(open) and { [0] = 1 } or {} end
  return open
end
-- the spots still to visit for a quest in the log (finished objectives left out)
function P.OpenPoints(id)
  local m = P.Meta(id)
  if not (m and m.lp) then return {} end
  local out = {}
  for li in pairs(P.OpenLines(id, m)) do
    for _, p in ipairs(m.lp[li] or {}) do out[#out + 1] = p end
  end
  return out
end
-- the spots of a planned step: only the objectives that step is for
function P.StepPoints(s)
  local out = {}
  if not s or s.type ~= "complete" then return out end
  for _, part in ipairs(s.parts or {}) do
    local m = P.Meta(part.id)
    local e = QS.log[part.id]
    if m and m.lp and not (e and e.complete) then
      local live = e and P.OpenLines(part.id, m)
      for _, li in ipairs(part.lines) do
        if not live or live[li] then
          for _, p in ipairs(m.lp[li] or {}) do out[#out + 1] = { p = p, id = part.id, li = li } end
        end
      end
    end
  end
  return out
end

-- ------------------------------------------------------------------ per-quest planning data
local meta = {}   -- [questID] = { givers, enders, obj = {centre, radius, pts}, time, kills, text }
local era = 0                    -- goes up when what was worked out about the quests counts no more
local function forgetAll() wipe(meta); era = era + 1 end
function P:Reset() forgetAll() end
-- how long objectives really take you (learned while you play, Learn.lua): 1 = as estimated
local K = 1
local function effort(m)
  local work = P.WorkTime and m.id and P.WorkTime(m.id, m) or (m.time or 0) * K
  return m.effort - (m.time or 0) + work
end
function P.Effort(m)
  if not (m and m.effort) then return nil end
  return memo("effort", m.id or m, effort, m)
end
function P.ForgetMeta(id) meta[id] = nil; era = era + 1 end

local function points(keys)
  local out = {}
  for _, k in ipairs(keys or {}) do
    for _, p in ipairs(D:Points(k)) do
      p.key = p.key or k
      out[#out + 1] = p
    end
  end
  return out
end

-- an item's drop sources without the mobs an easier mob stands in for (T-0003). A mob's spawns on a map are left
-- out when another source mob there stands in for it:
--   * 3+ levels lower, but not more than 5 below the quest (no grey mobs worth nothing)
--   * drops the item at least 90 % as often, and at least half as often as the best source (the route keeps it)
--   * no tougher by rank (normal < rare < elite < rare elite < boss)
--   * as many spawns there, near enough: at least 3 and at least a third of the other's, in the same part of the
--     map (centres under 0.3 apart) - one named NPC or a caged one never replaces a camp
-- (ForeverDB often has one placeholder rate for every source of an item, so the rate alone says little.)
-- Dungeon spawns (the entrance's spot) never count. Vendors / objects / containers always stay.
-- Returns the sources still wanted (D:ItemSources order) and `cut` = { [key] = { [uiMap] = true } }, the maps whose spawns of that mob to skip.
local RANK_TOUGH = { [0] = 0, [4] = 1, [1] = 2, [2] = 3, [3] = 4 }
local function srcMaps(key)
  local maps, dungeon = {}, false
  for k, p in ipairs(D:Points(key) or {}) do
    if k % 50 == 0 then D.Pause() end
    if p.dungeon then dungeon = true
    else
      local mp, mx, my = D:MapPos(p)
      if mp and mx and my then
        local g = maps[mp]
        if not g then g = { n = 0, x = 0, y = 0 }; maps[mp] = g end
        g.n, g.x, g.y = g.n + 1, g.x + mx, g.y + my
      end
    end
  end
  return maps, dungeon
end
function P.EasierSources(srcs, qlevel)
  local mobs, top = {}, 0
  for _, s in ipairs(srcs or {}) do if (s.chance or 0) > top then top = s.chance end end
  for _, s in ipairs(srcs or {}) do
    if not s.vendor and not s.via and type(s.key) == "string" and s.key:sub(1, 1) == "c" and (s.chance or 0) > 0 then
      local n = D:NPC(tonumber(s.key:sub(2)))
      local lv = n and (n[4] or n[3])
      if type(lv) == "number" then mobs[#mobs + 1] = { s = s, lv = lv, rank = RANK_TOUGH[n[5] or 0] or 0 } end
    end
  end
  if #mobs < 2 then return srcs, nil end
  local floor = type(qlevel) == "number" and qlevel - 5 or -math.huge
  local cut, gone = nil, {}
  for _, a in ipairs(mobs) do
    for _, b in ipairs(mobs) do
      if b ~= a and b.lv <= a.lv - 3 and b.lv >= floor and b.s.chance >= a.s.chance * 0.9
        and b.s.chance >= top * 0.5 and b.rank <= a.rank then
        if not a.maps then a.maps, a.dungeon = srcMaps(a.s.key) end
        if not b.maps then b.maps = srcMaps(b.s.key) end
        for mp, ga in pairs(a.maps) do
          local gb = b.maps[mp]
          if gb and gb.n >= math.max(3, ga.n / 3) then
            local dx, dy = ga.x / ga.n - gb.x / gb.n, ga.y / ga.n - gb.y / gb.n
            if dx * dx + dy * dy < 0.09 then
              cut = cut or {}
              cut[a.s.key] = cut[a.s.key] or {}
              cut[a.s.key][mp] = true
            end
          end
        end
      end
    end
    if cut and cut[a.s.key] then
      local left = a.dungeon
      for mp in pairs(a.maps) do if not cut[a.s.key][mp] then left = true break end end
      if not left then gone[a.s.key] = true end
    end
  end
  if not cut then return srcs, nil end
  local kept = {}
  for _, s in ipairs(srcs) do if not gone[s.key] then kept[#kept + 1] = s end end
  return kept, cut
end
-- a source's spawns, without the maps an easier mob covers
local function keptPoints(key, cut)
  local pts = D:Points(key) or {}
  local skip = cut and cut[key]
  if not skip then return pts end
  local out = {}
  for _, p in ipairs(pts) do
    local mp = P.MapOf(p)
    if p.dungeon or not (mp and skip[mp]) then out[#out + 1] = p end
  end
  return out
end

local questMeta
local function makeMeta(id)
  local info = QS:Info(id)
  if not info then return end
  local m = { info = info, id = id }
  m.givers = points(info.givers)
  m.enders = points(info.enders)
  if #m.givers == 0 and not info.startItem then return end
  if #m.enders == 0 then return end
  -- WoW Forever's new zones vs the classic (legacy) zones, as chosen in the survey
  local pr = Q.prefs
  if not (pr.forever and pr.legacy) and m.givers[1] and not (QS.log[id] and QS.log[id].complete) then
    local map = D:MapPos(m.givers[1])
    local isNew = map and P.FOREVER_MAPS[map]
    if (isNew and not pr.forever) or (not isNew and map and not pr.legacy) then return end
  end
  local x = info.x
  -- every objective is a "line" with its own spots, so a finished objective drops out of the route
  -- and the parts of a quest that are far apart can be done at different times
  local objPts, lines, extraT = {}, {}, 0
  local cur = 0                          -- the line the spots being added belong to (0 = the quest)
  local function addPts(list, key)
    for _, p in ipairs(list) do
      objPts[#objPts + 1] = { i = p.i, x = p.x, y = p.y, m = p.m, mx = p.mx, my = p.my, dungeon = p.dungeon,
        key = p.key or key, li = cur }
    end
  end
  local function newLine(l)
    lines[#lines + 1] = l
    cur = #lines
    l.n = P.Count(id, l.name, l.kind, l.key)
    return l
  end
  for _, c in ipairs(x[8] or {}) do
    local key = "c" .. c
    local n = D:NPC(c)
    newLine({ kind = "kill", key = key, name = D:Name(key), mlvl = n and n[4] or info.level })
    addPts(D:Points(key), key)
  end
  for _, o in ipairs(x[9] or {}) do
    local key = "o" .. o
    newLine({ kind = "use", key = key, name = D:Name(key) })
    addPts(D:Points(key), key)
  end
  -- items: drops, objects, vendors, containers; plus the items you need to make them (qx 21)
  local easier = {}                      -- [mob key] = maps where an easier mob drops the item as well (T-0003)
  local function itemObjective(it, need, part)
    local srcs = D:ItemSources(it)          -- every mob / object / vendor that has it
    -- a part you put together / use for this quest comes from around its giver when some source is there
    -- (Proving Allegiance: the Candle of Beckoning from the Crate of Candles next to Gunther, not a recorded
    -- "100 %" drop off a Stranglethorn gorilla); the rate of a source there may be unknown (0)
    -- (by distance from the giver, not by map: a source with one stray spot on a city's map rectangle must not
    -- push out the same camp's other mobs. A source counts as near within 3000 yd; once one is, sources with no
    -- spot within 4000 yd - another zone, another continent - are dropped. Only a real source counts as near: a
    -- vendor, an unknown rate (the crate: 0) or at least half the best rate, and not one inside a dungeon - a
    -- 0.1 % drop in Blackrock Spire must not turn A Little Slime Goes a Long Way into a dungeon run)
    -- (bug job T-0029: a thing you buy - Ice Cold Milk for Treats for Greatfather Winter - comes from a vendor near
    -- the giver when one sells it there, not from Stormwind's milk barrels: for an item that isn't a part only a
    -- vendor counts as near)
    local gp = m.givers[1]
    if gp and gp.i and #srcs > 1 then
      local topRate = 0
      for _, s in ipairs(srcs) do if (s.chance or 0) > topRate then topRate = s.chance end end
      local kept, anyNear, anyFar = {}, false, false
      -- (an item that isn't a part: with a vendor within 1500 yd of the giver on foot, those vendors are where you
      -- get it - Stormwind's milk barrels are 4000 yd from Greatfather Winter as the crow flies, Loch Modan's 1700,
      -- the Kharanos innkeeper 800 - and Menethil's innkeeper is 1100 yd across the mountains but 4800 on foot)
      local nearYd, keepYd = 3000, 4000
      local shops = {}
      if not part then nearYd = 1500 end
      for _, s in ipairs(srcs) do
        local best, bestOut
        for _, p in ipairs(D:Points(s.key) or {}) do
          if p.i == gp.i then
            local d = D.Dist(p, gp)
            if not best or d < best then best = d end
            if not p.dungeon and (not bestOut or d < bestOut) then bestOut = d end
          end
        end
        local real = s.vendor or (part and ((s.chance or 0) == 0 or s.chance >= topRate * 0.5))
        if real and bestOut and bestOut <= nearYd then anyNear = true end
        if not part and s.vendor and bestOut and bestOut <= nearYd then
          local foot
          for _, p in ipairs(D:Points(s.key) or {}) do
            if p.i == gp.i and not p.dungeon then
              local d = footYd(p, gp)
              if not foot or d < foot then foot = d end
            end
          end
          if foot and foot <= nearYd then shops[#shops + 1] = s end
        end
        if best and best <= keepYd then kept[#kept + 1] = s else anyFar = true end
      end
      if not part then
        if #shops > 0 and #shops < #srcs then srcs = shops end
      elseif anyNear and anyFar then srcs = kept end
    end
    srcs = P.ItemOnGround(it, srcs)
    if type(info.dungeon) ~= "number" then srcs = P.OutdoorSources(srcs) end
    -- (ticket T-0003, a player: "it's got me at elder mobs. Should route us to lower level mobs if both drop the
    -- same quest items" - Young / Diemetradon / Elder Diemetradon all drop Webbed Diemetradon Scale 80 %: where an
    -- easier mob drops it about as often, the harder one's spawns there are left out and the route goes to the easy one)
    local cut
    local top0 = srcs[1] and srcs[1].chance or 0     -- (the 50 % filter below: the rate of the best source before the cut)
    srcs, cut = P.EasierSources(srcs, info.level)
    for k, maps in pairs(cut or {}) do
      easier[k] = easier[k] or {}
      for mp in pairs(maps) do easier[k][mp] = true end
    end
    local best = srcs[1]
    -- (a vendor named on the line - "sold by X" - must be one the route can go to: when the best is a vendor with no
    -- spot on the giver's continent, the source with the spot nearest the giver there. Treats for Great-father
    -- Winter: not Nixxrax Fillamug in Booty Bay but what's in Durotar - bug job T-0029)
    local g0 = m.givers[1]
    if best and best.vendor and g0 and g0.i and type(info.dungeon) ~= "number" then
      local onIt = false
      for _, p in ipairs(D:Points(best.key) or {}) do if p.i == g0.i then onIt = true; break end end
      if not onIt then
        local bd, top1 = nil, 0
        for _, s in ipairs(srcs) do if (s.chance or 0) > top1 then top1 = s.chance end end
        for _, s in ipairs(srcs) do
          -- (a real source: a vendor, or at least half as likely as the best - not a 3 % mob drop)
          local real = s.vendor or (s.chance or 0) >= top1 * 0.5
          for _, p in ipairs(real and D:Points(s.key) or {}) do
            if p.i == g0.i and not p.dungeon then
              local d = D.Dist(p, g0)
              if not bd or d < bd then best, bd = s, d end
            end
          end
        end
      end
    end
    -- (the source named on the step - "drops from X" - and whose level sets the time: one the route goes to on
    -- the quest giver's map, not one cut there)
    local gm = cut and best and cut[best.key] and m.givers[1] and D:MapPos(m.givers[1])
    if cut and best and cut[best.key] and (gm == nil or cut[best.key][gm]) then
      -- (the rates are often one placeholder for every source: of those as likely, the one with the most spawns -
      -- not a single named or caged NPC)
      local pick, score
      for _, s in ipairs(srcs) do
        if not (cut[s.key] and (gm == nil or cut[s.key][gm])) then
          local n = 0
          for _, p in ipairs(keptPoints(s.key, cut)) do if gm == nil or P.MapOf(p) == gm then n = n + 1 end end
          local sc = math.floor((s.chance or 0) * 20 + 0.5) * 100000 + n
          if s.vendor then sc = sc + 1e9 end
          if not score or sc > score then pick, score = s, sc end
        end
      end
      best = pick or best
    end
    local l
    if not need then
      l = newLine({ kind = (best and best.vendor) and "buy" or "loot", key = "i" .. it, name = D:Name("i" .. it),
        from = best and best.key, srcs = {} })
    else
      cur = 0
    end
    if best then
      for _, s in ipairs(srcs) do
        if s.chance >= (top0 * 0.5) or s.vendor then
          addPts(keptPoints(s.key, cut), s.key)
          if l and s.key:sub(1, 1) == "c" and not s.vendor then l.srcs[#l.srcs + 1] = s.key end
        end
      end
      if l then
        local mob = best.key:sub(1, 1) == "c" and not best.vendor
        local n = mob and D:NPC(tonumber(best.key:sub(2)))
        l.mlvl = n and n[4] or info.level
        l.mob = mob
        l.chance = best.vendor and 1 or (best.chance > 0 and best.chance or 0.35)
        l.vendor = best.vendor
      elseif need then
        extraT = extraT + 30
      end
    end
    -- no known source: an item named after its owner ("Old Rot-Chum's Head") comes from that npc
    if not best then
      local owner = (D:EName("i" .. it) or ""):match("^(.-)'s ")
      local ids = owner and D:NPCByName(owner)
      if ids then
        best = { key = "c" .. ids[1], chance = 1 }
        if l then l.from, l.mob, l.chance, l.srcs = best.key, true, 1, { best.key } end
        for _, nid in ipairs(ids) do addPts(D:Points("c" .. nid), "c" .. nid) end
        if l then local n = D:NPC(ids[1]); l.mlvl = n and n[4] or info.level end
      end
    end
    -- no source, and you cook / make it from a recipe sold by a vendor next to the giver (within 1500 yd on foot):
    -- the step goes to that vendor (Treats for Greatfather Winter: the Gingerbread Cookies - the Recipe:
    -- Gingerbread Cookie from Wulmort Jinglepocket next to Greatfather Winter; the author note says the rest - bug
    -- job T-0029. Not a crafting quest with no giver, or a recipe sold far away: you may know it already)
    local g = m.givers[1]
    if not best and l and g and g.i then
      local rid = D:ItemByName("Recipe: " .. (D:EName("i" .. it) or ""))
      local near, bestD = {}, nil
      for _, s in ipairs(rid and D:ItemSources(rid) or {}) do
        if s.vendor then
          local mine = {}
          for _, p in ipairs(D:Points(s.key) or {}) do
            if p.i == g.i and not p.dungeon then
              local d = footYd(p, g)
              if d <= 1500 then
                mine[#mine + 1] = p
                if not bestD or d < bestD then best, bestD = s, d end
              end
            end
          end
          if #mine > 0 then near[#near + 1] = { s.key, mine } end
        end
      end
      if best then
        for _, e in ipairs(near) do addPts(e[2], e[1]) end
        l.from, l.recipe = best.key, rid
      end
    end
    return best ~= nil
  end
  for _, it in ipairs(x[10] or {}) do itemObjective(it) end
  -- the parts you put together (qx 21) are a step of their own: get them first, then the objective
  -- (A Sample of Slime: Felwood Slime Sample from the oozes, before the Corrupted Felwood Sample)
  local partLines = {}
  for k, it in ipairs(x[21] or {}) do
    local before = #lines
    itemObjective(it, nil, true)
    if #lines > before then
      local l = lines[#lines]
      l.part = it
      l.forItem = (x[10] and (#x[10] == #x[21] and x[10][k] or x[10][1])) or nil
      partLines[#partLines + 1] = #lines
    end
  end
  for _, k in ipairs(P.LOCKED[id] or {}) do
    local thing, part
    for li, l in ipairs(lines) do if l.key == k[1] then thing = l elseif l.part == k[3] then part = li end end
    if thing then
      thing.who = k[2]
      local n = D:Name(k[2])
      if n and n ~= "" then thing.name = thing.name .. " (" .. n .. ")" end
      if part then
        lines[part].opens = k[1]
        -- (a rogue can pick it, with Lockpicking 100: not held back)
        if Q.player.class ~= "ROGUE" then thing.after = { part } end
      end
    end
  end
  if #partLines > 0 then
    for li, l in ipairs(lines) do
      if not l.part and l.key and l.key:sub(1, 1) == "i" then
        local it = tonumber(l.key:sub(2))
        l.after = {}
        for _, pl in ipairs(partLines) do
          if not lines[pl].forItem or lines[pl].forItem == it then l.after[#l.after + 1] = pl end
        end
        if #l.after == 0 then l.after = nil end
      elseif not l.part and l.key and (l.kind == "kill" or l.kind == "use") and not D:HasSpawn(l.key) then
        -- a mob / object nobody has seen standing anywhere (only a map guess) appears when you use the parts
        -- (Lillith Nefara is summoned with the Candle of Beckoning): get them first
        l.after = {}
        for _, pl in ipairs(partLines) do if not lines[pl].forItem then l.after[#l.after + 1] = pl end end
        if #l.after == 0 then l.after = nil end
      end
    end
  end
  -- what players really looted for this quest (recordings): with a single item objective, those
  -- mobs are its sources (Paletusk Harvesting: Young Paletusk, not the classic Duskwood boars)
  -- (recorded spots inside a dungeon belong to that dungeon's quests only: one player who looted a Goblin
  -- Craftsman in the Deadmines before their Gingerbread Cookie counted made Treats for Greatfather Winter a Deadmines
  -- run - T-0029)
  local function recorded(pts)
    if type(info.dungeon) == "number" then return pts end
    local out = {}
    for _, p in ipairs(pts or {}) do if not p.dungeon then out[#out + 1] = p end end
    return out
  end
  local rec = D:QuestSources(id)
  local lootLines = {}
  for li, l in ipairs(lines) do if l.kind == "loot" then lootLines[#lootLines + 1] = li end end
  if #rec > 0 and #lootLines == 1 then
    cur = lootLines[1]
    local l = lines[cur]
    for _, k in ipairs(rec) do
      local raw = keptPoints(k, easier)
      local pts = recorded(raw)
      -- (a recorded mob whose spots were all inside a dungeon, for a quest out in the world: not a source at all)
      if #pts > 0 or (not easier[k] and (#raw == 0 or #pts == #raw)) then
      addPts(pts, k)
      if k:sub(1, 1) == "c" then
        l.srcs = l.srcs or {}
        l.srcs[#l.srcs + 1] = k
        if not l.mob then l.mob, l.chance = true, 0.5 end
      end
      end
    end
  end
  -- an objective with sources in several zones: the ones on the quest giver's map win (WoW Forever
  -- reuses classic items; their classic drops are elsewhere)
  local gmap = m.givers[1] and D:MapPos(m.givers[1]) or (m.enders[1] and D:MapPos(m.enders[1]))
  -- only lines whose spots are spread far apart can be in several zones: skip the map lookups otherwise
  local spread = {}
  for _, p in ipairs(objPts) do
    local li = p.li
    if li and li > 0 then
      local b = spread[li]
      if not b then b = { p.i, p.x, p.x, p.y, p.y, false }; spread[li] = b end
      if p.i ~= b[1] then b[6] = true end
      if p.x < b[2] then b[2] = p.x elseif p.x > b[3] then b[3] = p.x end
      if p.y < b[4] then b[4] = p.y elseif p.y > b[5] then b[5] = p.y end
    end
  end
  local wide = false
  for _, b in pairs(spread) do
    if b[6] or (b[3] - b[2]) > 2000 or (b[5] - b[4]) > 2000 then wide = true; break end
  end
  if gmap and wide then
    local onMap = {}
    for k, p in ipairs(objPts) do
      if k % 50 == 0 then D.Pause() end
      if p.li and p.li > 0 then
        if D:MapPos(p) == gmap then onMap[p.li] = true end
      end
    end
    local keep = {}
    for k, p in ipairs(objPts) do
      if k % 50 == 0 then D.Pause() end
      if not (p.li and p.li > 0 and onMap[p.li]) or D:MapPos(p) == gmap then keep[#keep + 1] = p end
    end
    objPts = keep
  end
  cur = 0
  local trig = D:TriggerPoints(id)
  -- a dungeon's quest (its quest sort is the dungeon): an "explore" spot the data puts outside, on the
  -- zone's map, is the dungeon's own map position read as the zone's (Destruction in Deadmines: Westfall
  -- 52, 49 - a graveyard). Not a place to go: the dungeon's entrance (below) is.
  -- (spots on the instance's own map - a battleground's - are kept)
  if #trig > 0 and type(info.dungeon) == "number" then
    local inside = {}
    for _, p in ipairs(trig) do if p.i ~= 0 and p.i ~= 1 then inside[#inside + 1] = p end end
    trig = inside
  end
  if #trig > 0 then
    newLine({ kind = "explore", key = "t" .. id, name = "Explore the area" })
    for _, p in ipairs(trig) do p.key = "t" .. id end
    addPts(trig, "t" .. id)
    cur = 0
  end
  -- hidden objectives (use the cannon ...): their spots and targets (qx 22 / 23)
  for map, pts in pairs(x[22] or {}) do
    for j = 1, #pts - 1, 2 do
      local inst, wx, wy = D:WorldPos(tonumber(map) or map, pts[j] / 1000, pts[j + 1] / 1000)
      if inst then objPts[#objPts + 1] = { i = inst, x = wx, y = wy, key = "t" .. id, li = 0 } end
    end
    extraT = math.max(extraT, 40)
  end
  for _, ref in ipairs(x[23] or {}) do
    if ref:sub(1, 1) ~= "i" then addPts(D:Points(ref), ref) end
  end
  -- objectives with no spots at all: where you (or other players) made progress on this quest, and
  -- for a quest in your log the game's own quest marker
  local missing = #lines == 0
  for li in ipairs(lines) do
    local has = false
    for _, p in ipairs(objPts) do if p.li == li then has = true; break end end
    if not has then missing = true end
  end
  if missing and #objPts > 0 then
    cur = 0
    addPts(recorded(D:QuestSpots(id)))
  end
  if missing and QS.log[id] then
    local wp = D:QuestWaypoint(id)
    if wp then cur = 0; addPts({ wp }, "q" .. id); m.fromGame = true end
  end
  -- where players actually made progress / what they looted for it (recordings)
  if #objPts == 0 then
    addPts(recorded(D:QuestSpots(id)))
    for _, k in ipairs(D:QuestSources(id)) do addPts(recorded(D:Points(k)), k) end
    if #objPts > 0 then m.recorded = true; extraT = math.max(extraT, 120) end
  end
  -- "WANTED: Name" quests: the wanted npc
  if #objPts == 0 then
    local wanted = (info.etitle or info.title):match("^[Ww][Aa][Nn][Tt][Ee][Dd]:%s*(.+)$")
    for _, nid in ipairs(wanted and D:NPCByName(wanted) or {}) do addPts(D:Points("c" .. nid), "c" .. nid) end
    if #objPts > 0 then extraT = math.max(extraT, 90) end
  end
  -- quests of a dungeon with no spots outside: the dungeon's entrance
  if #objPts == 0 and type(info.dungeon) == "number" and #lines > 0 then
    addPts(D:Entrance(info.dungeon))
  end
  -- any objective inside a dungeon makes it a dungeon quest (group run)
  for _, p in ipairs(objPts) do
    if p.dungeon then m.dungeon = p.dungeon; break end
  end
  if m.dungeon then
    if not (Q.prefs.dungeons or QS.log[id] or (P.dset and P.dset[id]) or (P.focusSet and P.focusSet[id]) or (P.goalSet and P.goalSet[id]) or Q.ClassPick and Q.ClassPick.Picked(id)) then return end
    local d = D:Dungeon(m.dungeon)
    m.dungeonName = d and d[1] or L["a dungeon"]
    -- Scarlet Monastery / Dire Maul: the wing it's done in (one wing: its name; dungeon mode for a wing: that one)
    local DG = Q.Dungeons
    local inst = DG and DG.InstanceOf and DG.InstanceOf(m.dungeon)
    local wn = inst and DG.WingNamesOfQuest(inst, id)
    if wn and #wn >= #(DG.Wings(inst) or {}) and not (Q.char.dmode == m.dungeon and Q.char.dwing) then wn = nil end   -- every wing
    if wn then
      local mine = Q.char.dmode == m.dungeon and Q.char.dwing
      local pick = (#wn == 1 and wn[1]) or nil
      if mine then for _, w in ipairs(wn) do if w == mine then pick = w end end end
      if pick then m.wing = pick; m.dungeonName = m.dungeonName .. " - " .. pick
      else m.dungeonName = m.dungeonName .. " (" .. table.concat(wn, ", ") .. ")" end
    end
    local only = {}
    for _, p in ipairs(objPts) do if p.dungeon == m.dungeon then p.li = 0; only[#only + 1] = p end end
    objPts = only
  end
  m.lines, m.extraT, m.elite = lines, extraT, info.elite
  -- the spots of each line, kept near that line's main area; the line's centre
  m.lp, m.lc = {}, {}
  if #objPts > 0 then
    local by = {}
    for _, p in ipairs(objPts) do
      local li = p.li or 0
      if li > 0 and not lines[li] then li = 0 end
      by[li] = by[li] or {}
      table.insert(by[li], p)
    end
    local all = {}
    for li, pts in ordered(by) do
      local c = D.Cluster(pts, 200, m.givers[1] or m.enders[1])
      local near = {}
      for _, p in ipairs(pts) do if D.Dist(p, c) <= 1200 then near[#near + 1] = p end end
      near = P.DropOutliers(near)
      -- (the centre in a group left out - stray spots right at the giver: the centre of what's left)
      local inNear = false
      for _, p in ipairs(near) do if p == c then inNear = true; break end end
      if not inNear and near[1] then c = D.Cluster(near, 200, m.givers[1] or m.enders[1]) end
      -- hundreds of spawn spots (It Takes Guts: 862) say no more than ~60 spread over the area
      if #near > 60 then
        local thin, step = {}, #near / 60
        for j = 1, 60 do thin[j] = near[math.floor((j - 1) * step) + 1] end
        near = thin
      end
      for _, p in ipairs(near) do all[#all + 1] = p end
      m.lp[li], m.lc[li] = near, c
    end
    local c, r, mem = D.Cluster(all, 200, m.givers[1] or m.enders[1])
    m.obj = { centre = c, radius = r, pts = all, members = mem }
    m.zeroParts = P.ZeroIsParts(m, x)
  elseif #lines > 0 then
    m.objUnknown = true           -- objectives without known places: shown, but not routed
  end
  m.time, m.kills = P.QuestTime(id, m, info.level), P.QuestKills(m, info.level)
  -- rough effort from the giver: walk to the objectives, do them, walk to the ender
  local g = m.givers[1] or m.enders[1]
  local mid = m.obj and m.obj.centre or g
  local e = D.Nearest(mid, m.enders)
  m.effort = travel(g, mid, info.level) + m.time + travel(mid, e, info.level)
  -- dungeon quests are picked up on the way; the run itself is planned when you have them
  if m.dungeon then m.effort = m.effort - m.time + 300 end
  -- hostile elites where the objectives are (for "solo only" / "easy elites")
  if m.obj and Q.prefs.elite ~= "group" then
    local lv = Q.player.level or 1
    local minLv = (Q.prefs.elite == "some") and (lv + 2) or (lv - 4)
    -- an elite camp, not one named elite at the edge: a good share of the objective spots have
    -- elites right next to them
    local pts, hits, first = m.obj.pts, 0, nil
    for _, p in ipairs(pts) do
      D.Pause()
      local nid, elv = D:EliteNear(p, 40, minLv)
      if nid then hits = hits + 1; first = first or { nid = nid, lvl = elv } end
    end
    if first and (hits >= math.max(2, #pts * 0.35) or (#pts < 4 and hits >= 1)) then
      first.share = hits / #pts
      m.eliteNear = first
    end
  end
  return m
end
-- Kept when it's done. It can take more than one frame (D.Pause), and a route that is dropped halfway never comes back to it: somebody else who asks
-- meanwhile, or the next route, works it out himself. (Asked for the quest it is just working on: nil, or it would never end)
local making, makingAt = {}, {}
function questMeta(id)
  local m = meta[id]
  if m ~= nil then return m or nil end
  local me, t = coroutine.running() or "main", GetTime()
  if making[id] == me and (me == P.co or makingAt[id] == t) then return nil end
  making[id], makingAt[id] = me, t
  local from = era
  m = makeMeta(id)
  if making[id] == me then making[id], makingAt[id] = nil, nil end
  -- (the settings or your level changed meanwhile: for this one answer, not kept)
  if era == from then meta[id] = m or false end
  return m
end
P.Meta = questMeta

-- quests your settings leave out completely, even when they're in your log (picked up by hand or
-- by auto accept): dungeon quests with dungeons off, elite quests with "solo only". Reason or nil.
-- a quest on the party leader's route you follow (Party.lua): your settings don't leave it out
local function leaderQ(id) return P.sync and P.sync.quests and P.sync.quests[id] or false end
-- the quest you focused and the chain quests it needs (P.focusSet, set at the start of each build): like a
-- quest you added yourself, no setting (escorts, dungeon quests, elites, zones off, dungeon / event mode) keeps
-- it off the route
local function focusQ(id) return P.focusSet and P.focusSet[id] or false end
-- one your endgame goals need (Endgame.lua, P.goalSet): no setting keeps it off the route either, but it doesn't come before everything else
local function goalQ(id) return P.goalSet and P.goalSet[id] or false end
-- secrets mode is on for this build (following a leader: the leader's route, no secrets mode)
local function xmodeOn() return Q.char ~= nil and Q.char.xmode ~= nil and P.dset ~= nil and not P.Syncing() end
P.FocusQuest = focusQ
P.LeaderQuest = leaderQ

function P.Excluded(id)
  if P.dset and P.dset[id] then return end          -- dungeon mode: its quests and their chains
  if focusQ(id) or goalQ(id) then return end         -- the quest you focused (and its chain), your endgame goals
  if leaderQ(id) then return end                    -- the party leader's route
  if Q.char.forced and Q.char.forced[id] then return end   -- you added it yourself
  if Q.ClassPick and Q.ClassPick.Picked(id) then return end   -- a class quest you said yes to
  if Q.ClassPick and Q.ClassPick.Never(id) then return L["you skipped this class quest"] end
  local pr = Q.prefs
  local info = QS:Info(id)
  local x = (info and info.x) or D:QuestExtra(id) or {}
  local m = info and questMeta(id)
  if not pr.dungeons then
    local sort = x[11]
    if (info and info.dungeon) or (m and m.dungeon) or (sort and sort > 0 and D:Dungeon(sort)) then
      return L["dungeon quest - dungeon quests are off in your settings"]
    end
  end
  if pr.elite ~= "group" then
    if pr.elite == "solo" then
      for _, c in ipairs(x[8] or {}) do
        local n = D:NPC(c)
        if n and (n[5] or 0) >= 1 and (n[5] or 0) ~= 4 then
          return L("elite target (%s) - you picked solo only", n[1] or "elite")
        end
      end
    end
    if m and m.eliteNear then
      local n = D:NPC(m.eliteNear.nid)
      return L("elites where the objectives are (%s, level %d) - you picked %s", n and n[1] or "elite",
        m.eliteNear.lvl or 0, pr.elite == "solo" and L["solo only"] or L["easy elites"])
    end
  end
end

-- ------------------------------------------------------------------ value
local rawValue
local function questValue(id, level)
  return memo("value", id * 100 + (level or 0), rawValue, id, level) or 0
end
function rawValue(id, level)
  local m = questMeta(id)
  if not m then return 0 end
  local pr, info = Q.prefs, m.info
  local xp = QS.RewardXP(id, level)
  local v = xp * 1.25 + m.kills * 0.6
  local money = QS.RewardMoney(id)
  if money > 0 then
    v = v + money / 20                                 -- real quest money (ForeverDB qrw)
  else
    v = v + xp * 0.15                                  -- no money data: gold follows quest level
  end
  if pr.gear ~= "off" then
    local ok, up = pcall(G.QuestUpgrade, G, id)   -- gear advice must never stop the route
    if ok and up then v = v + math.min(1, up.pct / 25) * QS.QuestXP(level, level) * (pr.gear == "route" and 1.5 or 0.6) end
  end
  -- (nearly every quest gives some reputation: by how much, and not one you're exalted with already)
  if pr.rep and info.rep then v = v + QS.QuestXP(level, level) * 0.8 * math.min(1, P.RepGain(id) / 250) end
  if goalQ(id) then v = v + QS.QuestXP(level, level) end          -- (your endgame goals: worth a quest more)
  -- the slowest quests too: every quest is worth doing, whatever it gives (the walk decides the order)
  if pr.style == "complete" then v = math.max(v, QS.QuestXP(level, level) * 1.2) + QS.QuestXP(level, level) * 0.6 end
  if info.class then v = v + xp * 1.5 end            -- class quests unlock spells / gear
  -- (a kind you took along although it pays little: grey, repeatable, battleground ... On the way it's worth stopping for; it never outweighs a real one)
  if P.Asked(id, m) then v = math.max(v, QS.QuestXP(level, level) * 0.5) end
  return v
end
P.Value = questValue
-- the most reputation a quest gives with one faction you aren't exalted with
function P.RepGain(id)
  local most, l = 0, (D:QuestExtra(id) or {})[15] or {}
  for i = 1, #l - 1, 2 do
    if type(l[i + 1]) == "number" and l[i + 1] > most and (QS.Standing(l[i]) or 0) < 8 then most = l[i + 1] end
  end
  return most
end
-- a kind of quest that is on the route only because you took its tile along (Your guide)
function P.Asked(id, m)
  local i = m.info
  return i.class or i.prof or i.repeatable or i.event or i.seasonal or i.secret or i.dungeon or m.dungeon or i.elite and Q.prefs.elite ~= "solo"
    or i.level <= QS.GreyLevel(Q.player.level or 1) or P.Kind(id) == "pvp" or false
end
-- added, focused, a goal, the leader's, dungeon / event mode: your own pick, no rule for a kind of quest holds it back
local function picked(id) return (P.dset or Q.char.forced and Q.char.forced[id] or focusQ(id) or goalQ(id) or leaderQ(id) or P.prefer[id] or Q.ClassPick and Q.ClassPick.Picked(id)) and true or false end
-- a dungeon quest waits in your log until you go there with a group (the tile says so): alone, outside, its run comes last
local function parked(id, m, st)
  return m.dungeon and not picked(id) and not st.inDungeon and not D.INSTANCE_AREA[st.pos and st.pos.i or 0] and not (IsInGroup and IsInGroup()) or false
end
-- "Quests to a new place": one that only sends you on is taken when you pass its giver, and never leads you anywhere itself. Not in your log yet
local function sendsOn(id, m)
  return m.info.breadcrumbFor and #(m.lines or {}) == 0 and Q.prefs.breadcrumbs ~= "all" and not QS.log[id] and not picked(id)
    and not (Q.ClassPick and Q.ClassPick.Before(id)) or false          -- (a class quest waits for this one: it is finished)
end
P.BY_THE_WAY = 400

-- ------------------------------------------------------------------ simulation
-- where the route starts: where you are - or, while dead / a ghost, where you died (running back
-- from the graveyard doesn't change the plan)
function P.Here()
  if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") and P.deathPos then return P.deathPos end
  -- on a flight: plan from where it lands
  local to = Q.Flight and Q.Flight:FlyingTo()
  if to and UnitOnTaxi and UnitOnTaxi("player") then return to end
  return D:PlayerPos()
end
Q:On("PLAYER_DEAD", function() P.deathPos = D:PlayerPos() end)
local function alive()
  if not (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then
    if P.deathPos then P.deathPos = nil; P:Replan(1) end
  end
end
Q:On("PLAYER_ALIVE", alive)
Q:On("PLAYER_UNGHOST", alive)
-- one dungeon, whichever of its two area ids (its zone's and its instance's) each side has
function P.SameDungeon(a, b)
  if not (a and b) then return false end
  if a == b then return true end
  local na, nb = (D:Dungeon(a) or {})[1], (D:Dungeon(b) or {})[1]
  return na ~= nil and na == nb
end
-- Dire Maul / Scarlet Monastery: one instance, wings run (and locked) apart. A wing's index from its short name
-- (a quest's m.wing), and whether a dungeon spot's NPC / object stands in a wing (nil wing: any)
function P.WingIdx(area, short)
  local DG = Q.Dungeons
  local w = short and DG and DG.Wings and DG.InstanceOf and DG.Wings(DG.InstanceOf(area))
  for _, wg in ipairs(w or {}) do if wg.short == short or wg.name == short then return wg.idx end end
end
function P.InWing(p, wing)
  if not (wing and p and p.dungeon and p.key) then return true end
  local DG = Q.Dungeons
  local inst = DG and DG.InstanceOf and DG.InstanceOf(p.dungeon)
  local ws = inst and DG.WingsOfKey and DG.WingsOfKey(inst, p.key)
  return not ws or ws[wing] == true
end
local toldFailed = {}
local function newState()
  local st = {
    done = setmetatable({}, { __index = QS.done }),
    log = {},               -- [questID] = "obj" | "ready"
    level = Q.player.level,
    xp = UnitXP and UnitXP("player") or 0,
    pos = P.Here(),
    time = 0,
    count = 0,
    bought = {},
    fp = {},
    explored = {},
    tasks = {},                         -- route tasks done in the simulation (books, secrets, pets ...)
    blocked = Q.char.blocked or {},
    lastKey = Q.char.lastDone,          -- the last thing you really did (for the author's route rules)
  }
  if Q.QuestNeeds then Q.QuestNeeds.Mark() end
  -- where this route was worked out from (the walk watcher below re-plans once you're well away from it)
  if st.pos and st.pos.i then P.builtPos = { i = st.pos.i, x = st.pos.x, y = st.pos.y } end
  -- the dungeon you're in (its run's spots are the entrance's, so after a run the route still is in there)
  st.inDungeon = st.pos and D.INSTANCE_AREA and D.INSTANCE_AREA[st.pos.i] or nil
  if st.inDungeon and Q.Dungeons and Q.Dungeons.WingHere then
    local wg = Q.Dungeons.WingHere(st.pos.i)
    st.inWing = wg and wg.idx or nil
  end
  st.open = {}
  for id, e in pairs(QS.log) do
    -- (it isn't routed any more: said once)
    if e.failed ~= true then toldFailed[id] = nil
    elseif not toldFailed[id] then toldFailed[id] = true; Q:Print((e.title or ("#" .. id)) .. ": " .. L["failed - abandon it and take it again"]) end
    st.log[id] = e.complete and "ready" or "obj"
    local m = not e.complete and questMeta(id)
    if m then
      st.open[id] = P.OpenLines(id, m, true)
      -- every objective done (the log just hasn't flagged it yet)
      if not next(st.open[id]) and #m.lines > 0 then st.log[id] = "ready" end
    end
    st.count = st.count + 1
  end
  return st
end

local function gainXP(st, xp)
  st.xp = st.xp + xp
  while st.level < (Q.player.maxLevel or 60) and st.xp >= QS.XPToLevel(st.level) do
    st.xp = st.xp - QS.XPToLevel(st.level)
    st.level = st.level + 1
  end
end

-- ------------------------------------------------------------------ escort / cooking opt-out
local function hasBit(v, b) return v and (math.floor(v / b) % 2 == 1) end
local kindCache = {}
-- what the quest's own text said when it was offered (Auto.lua): false = flagged like an escort but
-- isn't one. Kept account-wide (QuesticusDB.escortSeen) - quest text is the same for every character.
function P.LearnEscort(id, isEsc)
  if not id then return end
  Q.db.escortSeen = Q.db.escortSeen or {}
  if Q.db.escortSeen[id] ~= isEsc then
    Q.db.escortSeen[id] = isEsc
    kindCache[id] = nil
    if P.Reset then P:Reset() end
    if P.BuildAsync then P:BuildAsync() end
  end
end
function P.Kind(id)
  local k = kindCache[id]
  if k == nil then
    k = P.StaticKind(id) or false
    if k == "escort" and Q.db and Q.db.escortSeen and Q.db.escortSeen[id] == false then k = false end
    kindCache[id] = k
  end
  if k then return k end
  local e = QS.log[id]
  for _, o in ipairs(e and e.objectives or {}) do
    if o.text and not Q.Secret(o.text) and o.text:lower():find("escort", 1, true) then return "escort" end
  end
end
function P.StaticKind(id)
  if Q.Secrets and Q.Secrets.Is(id) then return "secret" end
  local info = QS:Info(id)
  local x = (info and info.x) or D:QuestExtra(id) or {}
  if not info then local q = D:Quest(id); info = q and { title = q[1] } end
  -- battleground quests (Warsong Gulch, Arathi Basin, Alterac Valley, WoW Forever's Darkspear Islands)
  -- and other PvP quests
  local zone = x[11]
  if zone == 3277 or zone == 3358 or zone == 2597 or zone == 16606 then return "pvp" end
  local tl = (info and (info.etitle or info.title) or ""):lower()
  if tl:find("warsong", 1, true) or tl:find("arathi basin", 1, true) or tl:find("alterac valley", 1, true)
    or tl:find("darkspear islands", 1, true)
    or tl:find("battleground", 1, true) or tl:find("pvp", 1, true) then return "pvp" end
  if hasBit(x[12], 2) and hasBit(x[13], 2) then return "escort" end
  -- WoW Forever's own quests have no flags: go by the usual escort titles
  local t = (info and (info.etitle or info.title) or ""):lower()
  if t:find("escort", 1, true) or t:find("'s escape$") or t == "the escape" then return "escort" end
  local skill = x[14]
  if (type(skill) == "table" and skill[1] == 185) or skill == 185 or x[11] == -304 then return "cooking" end
  local r = QS.Rewards(id)
  for _, list in ipairs({ r and r[3] or {}, r and r[4] or {} }) do
    for _, it in ipairs(list) do
      local rec = D:Item(it)
      if rec and rec[5] == 9 then return "recipe" end
    end
  end
end
-- an opted-out quest is still worth it when its chain leads to gear for you or a dungeon
local KIND_NAMES = { escort = "Escort quest", cooking = "Cooking quest", recipe = "Recipe quest", pvp = "PvP quest" }
local neededFor
function P.NeededFor(id) return memo("needed", id, neededFor, id) end
function neededFor(id)
  local seen, q, n = {}, id, 0
  while q and not seen[q] and n < 10 do
    seen[q] = true
    n = n + 1
    local info = QS:Info(q)
    if not info then break end
    if q ~= id then
      if info.dungeon and Q.prefs.dungeons then return L("leads to %s (dungeon)", info.title) end
      if Q.prefs.gear ~= "off" then
        local ok, up = pcall(G.QuestUpgrade, G, q)
        if ok and up then return L("leads to %s (a gear upgrade for you)", info.title) end
      end
    else
      local ok, up = pcall(G.QuestUpgrade, G, q)
      if ok and up and Q.prefs.gear ~= "off" then return L["its reward is a gear upgrade for you"] end
    end
    q = info.x and info.x[7]
  end
end
P.keepWhy = {}
local optedOut
function P.OptedOut(id) return optedOut(id) end
function optedOut(id)
  -- a Winter Veil present before December 25 (T-0029): not even event mode can take it yet
  if Q.Events and Q.Events.Locked and Q.Events.Locked(id) and not QS.log[id] then return true end
  if P.dset and P.dset[id] then return false end
  -- library books and their rewards: Books.lua routes them (pick up, bank, hand in)
  if Q.Books and Q.Books.Handles(id) then return true end
  if Q.char.forced and Q.char.forced[id] then return false end
  -- an unsolved secret's quest: its giver only shows up under conditions nobody has found yet (T-0025 / T-0028)
  if Q.Secrets and Q.Secrets.Hidden and Q.Secrets.Hidden(id) then return true end
  if P.ZoneOff(id) then return true end
  if P.Excluded(id) then return true end
  local kind = P.Kind(id)
  if not kind then return false end
  local pr = Q.prefs
  local want = (kind == "escort" and pr.escort ~= false) or ((kind == "cooking" or kind == "recipe") and pr.cooking ~= false)
    or (kind == "pvp" and pr.pvp == true)
  if want then return false end
  -- secret quest chains (easter eggs): only with their tile on the page Your guide
  if kind == "secret" then return not (Q.Secrets and Q.Secrets.Wanted()) end
  if kind == "pvp" or kind == "escort" then return true end   -- PvP / escort quests off: no exceptions
  -- (an escort you add yourself - tracker "+", a dungeon's "Get all quests" - still goes on the route)
  local need = P.NeededFor(id)
  if need then
    P.keepWhy[id] = L[KIND_NAMES[kind]] .. L[" - kept because the chain needs it: "] .. need
    return false
  end
  return true
end

-- an escort in your log with escorts turned off: no objective work (abandon it, or add it in the
-- tracker to do it anyway)
function P.EscortOff(id)
  if Q.prefs.escort ~= false or (Q.char.forced and Q.char.forced[id]) or (P.dset and P.dset[id]) or leaderQ(id) or focusQ(id) then return false end
  return P.Kind(id) == "escort"
end

-- quests in the level window that are worth routing at all
-- following the party leader's route (Party.lua): P.sync = { leader, order = { ["accept:123"] = 1, ... },
-- quests = { [id] = true } } - the leader's quests at any level, in the leader's order
function P.Syncing() return P.sync ~= nil and P.sync.order ~= nil end
local function syncIdx(a)
  local order = P.sync and P.sync.order
  if not order then return nil end
  local best
  if a.type == "task" then return a.task and a.task.sync and order[a.task.sync] or nil end
  if a.type == "buy" and a.item then best = order["buy:" .. a.item] end
  for _, id in ipairs(a.bundle or { a.id }) do
    local k = id and order[a.type .. ":" .. id]
    if k and (not best or k < best) then best = k end
  end
  return best
end
P.SyncIdx = syncIdx

-- following the party leader: a quest of your own (one the leader can't do or has done - Mrs. Dalson's
-- Diary) that is right by the leader's route goes in right after the leader's step nearest to it, so you
-- do it as you both pass by (the leader gets a "Wait for <you>" step there)
local SLOT_NEAR = 250
function P.SyncSlot(p)
  local list = P.sync and P.sync.list
  if not (list and p and p.i) then return nil end
  local best, bd
  for _, e in ipairs(list) do
    if e.p and e.p.i == p.i then
      local d = D.Dist(e.p, p)
      if d <= SLOT_NEAR and (not bd or d < bd) then best, bd = e.n, d end
    end
  end
  return best and (best + 0.5) or nil
end
local function nearRoute(id)
  local m = questMeta(id)
  if not m then return false end
  local ok
  for _, g in ipairs(m.givers) do if P.SyncSlot(g) then ok = true; break end end
  if not ok and not P.HasStartItem(m.info) then return false end
  ok = false
  for _, e in ipairs(m.enders) do if P.SyncSlot(e) then ok = true; break end end
  if not ok then return false end
  for _, c in pairs(m.lc or {}) do if not P.SyncSlot(c) then return false end end
  return true
end

-- objectives the databases have no place for at all (no spawns, no drop sources with spawns, no map spots, not
-- inside a dungeon): the route couldn't take you there after you pick it up (Season of Discovery's Nightmare
-- Incursion missions, crafting writs ...). Not picked up on its own - with "The slowest quests" on it is, and
-- one you add yourself (tracker) or already have still gets its last-in-line "Do" step.
function P.Nowhere(m)
  if not m or m.obj or m.dungeon or #(m.lines or {}) == 0 then return false end
  return Q.prefs.style ~= "complete"
end
-- (own: your own quests alone, also while you follow a leader. P.sync stays as it is: a build can stop for a frame in
-- here, and be replaced by another one before it goes on)
local function candidates(st, own)
  local pr = Q.prefs
  local list = {}
  -- following the party leader: the leader's quests you can take, whatever their level or your settings
  if P.Syncing() and not own then
    for id in ordered(P.sync.quests) do
      if not st.log[id] and not Q.char.skipped[id] and QS:Available(id, st) then
        local m = questMeta(id)
        if m and (#m.givers > 0 or P.HasStartItem(m.info)) then list[#list + 1] = id end
      end
    end
    -- your own quests right by the leader's route (your usual choice of quests)
    local sync = P.sync
    if sync.list then
      for _, id in ipairs(candidates(st, true)) do
        if not sync.quests[id] and nearRoute(id) then list[#list + 1] = id end
      end
    end
    table.sort(list)
    return list
  end
  -- dungeon mode: only that dungeon's quests and the chains leading to them, any level you can take
  if P.dset then
    for id in pairs(P.dset) do
      -- (a quest you took off the route - "Remove only <quest>" on a run, T-0033 - stays off in dungeon mode too)
      if not st.log[id] and not Q.char.skipped[id] and QS:Available(id, st) then
        local m = questMeta(id)
        if m and (#m.givers > 0 or P.HasStartItem(m.info)) then list[#list + 1] = id end
      end
    end
    table.sort(list)
    return list
  end
  -- every quest that still gives real XP (not just the last 6 levels: a level 38 quest is still
  -- worth it at 46 when it's right where you're questing anyway)
  local lo = pr.gray and 1 or (QS.GreyLevel(st.level) + 1)
  -- "no more than N levels below you" (survey); 0 / nil = anything that still gives XP
  -- the level window is your real level's (not the level the route expects you at later): the route
  -- is re-planned as you level, so a +2 setting never shows a quest more than 2 levels above you now
  local cur = Q.player.level or st.level
  if (pr.levelBelow or 0) > 0 then lo = math.max(lo, cur - pr.levelBelow) end
  local hi = cur + (pr.levelRange or 2)
  -- the part that doesn't depend on the simulated state: once per level window per build
  local static = memo("cands", lo * 1000 + hi, function()
    local out = {}
    -- (one quest with a thousand spots is long enough by itself: pauses inside it too. Only here - a pause inside a pcall is an error)
    D.pause = maybeYield
    for n, id in ipairs(QS.pool) do
      maybeYield()
      local info = QS:Info(id)
      -- holiday / world event quests only in event mode (or when the event is on and "Events that are
      -- on now in my normal route" is ticked)
      if info and info.level >= lo and (info.level <= hi or P.CityWork(id)) and not optedOut(id)
        and not (info.event and not (Q.Events and Q.Events.InRoute(info.event))) then
        local m = questMeta(id)
        if m and (#m.givers > 0 or P.HasStartItem(m.info)) and not P.Nowhere(m) then out[#out + 1] = id end
      end
    end
    D.pause = nil
    return out
  end)
  local seen = {}
  for _, id in ipairs(static or {}) do
    maybeYield()
    if not st.log[id] and QS:Available(id, st) then list[#list + 1] = id; seen[id] = true end
  end
  -- quests you added to the route yourself (tracker), whatever their level / zone / settings
  for id in ordered(Q.char.forced) do
    if not seen[id] and not st.log[id] and not Q.char.skipped[id] and QS:Available(id, st) and questMeta(id) then list[#list + 1] = id end
  end
  return list
end

-- the focused quest and the chain quests it still needs: offered whatever the level window, settings,
-- unguided mode or speed cut (a focus is your own pick)
local function withFocus(list, st)
  local fs = P.focusSet
  -- (and the class quest you said yes to: ClassPick.lua)
  local cp = Q.ClassPick and Q.ClassPick.Pulls() or {}
  if not fs and not P.goalSet and #cp == 0 then return list end
  local have = {}
  for _, id in ipairs(list) do have[id] = true end
  local cs = {}
  for _, id in ipairs(cp) do cs[id] = true end
  for _, set in ipairs({ fs or {}, P.goalSet or {}, cs }) do for id in ordered(set) do
    if not have[id] and not st.log[id] and not Q.char.skipped[id] and QS:Available(id, st) then
      local m = questMeta(id)
      if m and (#m.givers > 0 or P.HasStartItem(m.info)) then list[#list + 1] = id; have[id] = true end
    end
  end end
  return list
end

-- "Lowest level first" (user 2026-12-27: "add an option to do quest lowest to highest so green quests don't get left"): of the quests there are to
-- take or to do in the zone you're in, the lowest one first. Each level above it counts for a third, so one next door that is a level higher still
-- comes before a trip across the zone. What is taken where you stand, handed in or bought goes as always. Never across the world for a low one
-- (user 2026-12-27: "Low quests in the zone, does going across the world sound optimal and efficient to you?"): with the zone done the route goes on
-- to the one that pays best, as in any other order, and there it's the lowest first again
P.LOWER, P.LOWEST = 0.35, 12
function P.LowFirst() return Q.prefs.order == "low" and not P.dset and not P.Syncing() and not P.Unguided() end
function P.ZoneFirst() return Q.prefs.order == "zone" and not P.dset and not P.Syncing() and not P.Unguided() end
local function levelOf(a)
  local low
  for _, id in ipairs(a.bundle or { a.id }) do
    local i = QS:Info(id)
    if i and (not low or i.level < low) then low = i.level end
  end
  return low
end
P.LevelOf = levelOf
-- green for you (at least three levels lower), given in the zone you're in
local function green(id)
  local i = QS:Info(id)
  if not i or i.level > (Q.player.level or 1) - 3 or not P.areaFocus then return false end
  for _, g in ipairs(questMeta(id).givers) do if P.AreaOf(g) == P.areaFocus then return true end end
  return false
end

-- efficiency cut: without long quests only the better half of quests is worth a detour
local function effCut(list, st)
  if P.dset or P.Syncing() then return list end
  local style = Q.prefs.style
  if style == "complete" or #list < 6 then return list end
  -- measured by the ordinary quests alone: a kind you take along besides (grey, dungeon, repeatable ...) used to push as many of those out as came
  -- in, and was thrown out itself for paying little. Of those kinds only the ones that take longer than the ordinary ones kept
  local effs, sorted, work, slow = {}, {}, {}, {}
  for i, id in ipairs(list) do
    local m = questMeta(id)
    work[i] = P.Effort(m) + 30
    effs[i] = questValue(id, st.level) / work[i]
    if P.Asked(id, m) then slow[i] = true else sorted[#sorted + 1] = effs[i] end
  end
  table.sort(sorted)
  local share = style == "speed" and 0.45 or 0.15
  local cut = sorted[math.floor(#sorted * share) + 1] or 0
  local times = {}
  for i, w in ipairs(work) do if not slow[i] then times[#times + 1] = w end end
  table.sort(times)
  local longest = times[math.max(1, math.ceil(#times * (1 - share)))] or math.huge
  for i in pairs(slow) do
    local inf = questMeta(list[i]).info
    effs[i] = (work[i] <= longest or inf.class) and math.huge or effs[i]
  end
  local out, dropped = {}, {}
  local low = P.LowFirst()
  for i, id in ipairs(list) do
    -- anything picked up right around you is always worth it (same hub, a few seconds)
    local near = st.pos and D.Dist(st.pos, D.Nearest(st.pos, questMeta(id).givers)) <= 350
    if near or effs[i] >= cut or (Q.char.forced and Q.char.forced[id]) or low and green(id) then out[#out + 1] = id else dropped[#dropped + 1] = id end
  end
  -- quests done together are nearly free: keep any whose objectives are where a kept quest (or one
  -- in your log) already takes you, and whose giver is on the way there
  local areas = {}
  local function addAreas(m) for _, c in ordered(m and m.lc) do areas[#areas + 1] = c end end
  for id in ordered(st.log) do addAreas(questMeta(id)) end
  for _, id in ipairs(out) do addAreas(questMeta(id)) end
  for _, id in ipairs(dropped) do
    local m = questMeta(id)
    local keep
    for _, c in ordered(m.lc) do
      for _, a in ipairs(areas) do
        if a.i == c.i and D.Dist(a, c) <= BUNDLE * 1.5 then keep = a; break end
      end
      if keep then break end
    end
    local g = keep and D.Nearest(keep, m.givers)
    if keep and (P.HasStartItem(m.info) or (g and g.i == keep.i and D.Dist(g, keep) <= 900)) then
      out[#out + 1] = id
      P.keptTogether = P.keptTogether or {}
      P.keptTogether[id] = true
    end
  end
  return out
end

-- time still needed for some lines of a quest: learned work time when there is one (split by the
-- lines' share of the estimate), else the estimate x your pace (K)
local function linesTime(id, m, lines, open, lv)
  local est, total = 0, 0
  for _, li in ipairs(lines) do
    local l = m.lines[li]
    local t
    if l then t = P.LineTime(m, l, lv, open[li])
    -- line 0: a dungeon quest's whole run (its full time - at least 1500 s - not the 0 s m.extraT often is),
    -- else the objectives without a line of their own
    elseif li == 0 and m.dungeon then t = P.QuestTime(id, m, lv)
    else t = ((m.extraT and m.extraT > 0) and m.extraT or 30) * (open[li] or 1) end
    est = est + t
  end
  local learned = Q.Learn and Q.Learn:WorkTime(id)
  if learned then
    total = P.QuestTime(id, m, lv)
    return learned * est / math.max(1, total), true
  end
  return est * K, false
end
P.LinesTime = linesTime
function P.WorkTime(id, m, lv)
  local learned = Q.Learn and Q.Learn:WorkTime(id)
  if learned then return learned, true end
  return P.QuestTime(id, m, lv or m.info.level) * K, false
end

-- Work nobody has to be a level for: everything it wants lies or stands in your own side's cities, no fight anywhere, and so does who gives
-- and takes it. How high the quest is says nothing then. (User 2027-01-02, Rocks to Rests, a level 15 quest at 11: eight boulders beside
-- the npc in the Valley of Honor. It was "too high", so it only came along with the step next to it, Hidden Enemies, at the other end of the city)
local HOME = { A = { [1453] = true, [1455] = true, [1457] = true }, H = { [1454] = true, [1456] = true, [1458] = true } }
-- (two warlock quests whose chest the data puts on the city's map, and which stands outside it among enemies)
local OUTSIDE = { [1501] = true, [1473] = true }
function P.CityWork(id, m)
  local home, i = HOME[Q.player.faction or ""], QS:Info(id)
  if not home or not i or OUTSIDE[id] then return false end
  -- (who gives and takes it first: the quest's whole record costs far more, and this is asked of every quest above your levels)
  for _, l in ipairs({ i.givers or {}, i.enders or {} }) do
    for _, k in ipairs(l) do for _, p in ipairs(D:Points(k)) do if p.dungeon or not home[D:MapPos(p) or 0] then return false end end end
  end
  m = m or questMeta(id)
  if not m then return false end
  if m.cityFor == Q.player.faction then return m.city end
  local function within(l) for _, p in ipairs(l or {}) do if p.dungeon or not home[p.m or 0] then return false end end return l ~= nil and #l > 0 end
  local ok = not m.dungeon and #m.lines > 0 and within(m.givers) and within(m.enders)
  for li, l in ipairs(ok and m.lines or {}) do
    if l.mob or not (l.kind == "loot" or l.kind == "use" or l.kind == "buy") or not within(m.lp[li]) then ok = false break end
  end
  m.cityFor, m.city = Q.player.faction, ok
  return ok
end
-- is a quest's level one you do quests of?
function P.InLevel(id, level) return level <= (Q.player.level or 1) + (Q.prefs.levelRange or 2) or P.CityWork(id) end

-- the open lines of a quest grouped by place: lines whose areas are close are done in one go
local GROUP = 2 * BUNDLE
local function groupsOf(id, m, open)
  local out = {}
  for li in ordered(open) do
    -- an objective made from parts waits while its parts are still open
    local l = m.lines[li]
    local wait = false
    if l and l.after then for _, pl in ipairs(l.after) do if open[pl] then wait = true end end end
    local c = (not wait) and m.lc[li] or nil
    if c then
      local g
      -- buying from a vendor is a town errand of its own, never one trip with mobs out in the fields
      -- (The Chill of Death: Coarse Thread in Brill, Duskbat Pelts north of it)
      local buy = l and l.vendor and true or false
      for _, gg in ipairs(out) do
        if gg.centre.i == c.i and D.Dist(gg.centre, c) <= GROUP and (gg.buy or false) == buy then g = gg; break end
      end
      if g then g.lines[#g.lines + 1] = li
      else out[#out + 1] = { id = id, lines = { li }, centre = c, buy = buy or nil } end
    end
  end
  for _, g in ipairs(out) do table.sort(g.lines) end
  return out
end
-- both points in the same zone (ForeverDB's zone borders): dungeon mode finishes the chain quest of the
-- zone you're in before it sends you off
local function sameZone(a, b)
  if not (a and b) or a.i ~= b.i or not D.ZoneAt then return false end
  local za = D:ZoneAt(a.i, a.x, a.y)
  return za and za ~= 0 and za == D:ZoneAt(b.i, b.x, b.y) or false
end
local function nearestIn(pos, m, lines)
  local best, bd
  for _, li in ipairs(lines) do
    for _, p in ipairs(m.lp[li] or {}) do
      if pos and p.i == pos.i then
        local d = D.Dist(pos, p)
        if not bd or d < bd then best, bd = p, d end
      elseif not best then best = p end
    end
  end
  return best
end

-- going to `to` from `from`, how much further you'd be from objectives still waiting nearby (you'd
-- have to come back for them). `skip[g]` = groups the action itself does.
local PENDING = 700
local TOWN = 250                       -- hand-ins this close together count as one trip to town
local function detour(pending, from, to, lv, skip)
  if not (from and to) then return 0 end
  local best, bd
  for _, g in ipairs(pending) do
    if not (skip and skip[g]) and g.centre.i == from.i then
      local d = D.Dist(from, g.centre)
      if d <= PENDING and (not bd or d < bd) then best, bd = g, d end
    end
  end
  if not best then return 0 end
  -- the walk back counts in full: you'll have to come here again for them
  local extra = travel(to, best.centre, lv) - travel(from, best.centre, lv)
  return extra > 0 and extra or 0
end

-- ------------------------------------------------------------------ exploration (completionist)
-- the areas of a zone you haven't uncovered on the map yet: legacy.zones[map] (Explorer achievement
-- criteria with a map spot), checked against the map's explored textures and the criteria themselves
local exploreCache = {}
P.exploreCache = exploreCache
local function exploredKeys(map)
  local got = {}
  local E = C_MapExplorationInfo
  local ok, list = pcall(function() return E and E.GetExploredMapTextures and E.GetExploredMapTextures(map) end)
  for _, t in ipairs(ok and list or {}) do
    got[("%d:%d:%d:%d"):format(t.offsetX or 0, t.offsetY or 0, t.textureWidth or 0, t.textureHeight or 0)] = true
  end
  return got
end
function P.ExploreTargets(map)
  if exploreCache[map] then return exploreCache[map] end
  local out = {}
  local lgc = D.db and D.db.legacy
  local zone = lgc and lgc.zones and lgc.zones[map]
  if zone then
    local names = {}
    for _, a in ipairs((lgc.completion and lgc.completion[map] and lgc.completion[map].areas) or {}) do if a.key then names[a.key] = a.name end end
    local got = exploredKeys(map)
    for _, e in ipairs(zone) do
      if e.kind == "explore" and e.key and e.x and not got[e.key] and not (Q.char.explored and Q.char.explored[map .. ":" .. e.key]) then
        local done, cname
        if e.achievement and e.criteria and GetAchievementCriteriaInfoByID then
          local ok, cs, _, c = pcall(GetAchievementCriteriaInfoByID, e.achievement, e.criteria)
          done = ok and c == true
          -- (the area's name as the game writes it, in the client's language)
          if ok and not D.ENGLISH and type(cs) == "string" and cs ~= "" and not Q.Secret(cs) then cname = cs end
        end
        if not done then
          local i, x, y = D:WorldPos(map, e.x, e.y)
          if i then
            out[#out + 1] = { key = map .. ":" .. e.key, name = cname or names[e.key] or L["an unexplored area"], map = map,
              point = { i = i, x = x, y = y, m = map, mx = e.x, my = e.y } }
          else out.blind = (out.blind or 0) + 1                          -- (not seen yet, but no place for the arrow either)
          end
        end
      end
    end
  end
  exploreCache[map] = out
  return out
end
Q:Command("explore", "map exploration in the route on / off", function()
  Q.char.noExplore = not Q.char.noExplore or nil
  Q:Print(L["map exploration in your route: "] .. (Q.char.noExplore and "off" or "on"))
  wipe(exploreCache); P:Build()
end)
Q:On("MAP_EXPLORATION_UPDATED", function() wipe(exploreCache); P:Replan(1) end)
Q:On("ZONE_CHANGED", function() wipe(exploreCache) end)
-- reaching an explore step's spot counts as explored, even if the game's event doesn't come
-- (the spot is the middle of the area, so you've been inside it)
function P.CheckExplore(here)
  local s = P.steps and P.steps[1]
  if not (s and s.type == "explore" and s.area and here) then return end
  if D.Dist(here, s.area.point) < 20 then
    Q.char.explored = Q.char.explored or {}
    Q.char.explored[s.area.key] = true
    wipe(exploreCache)
    P:Replan(0.5)
    return true
  end
end
do
  local acc = 0
  local tick = Q.Worker()
  tick:SetScript("OnUpdate", function(_, el)
    acc = acc + (el or 0)
    if acc < 1.5 then return end
    acc = 0
    if P.steps and P.steps[1] and P.steps[1].type == "explore" then P.CheckExplore(D:PlayerPos()) end
  end)
end
-- areas worth a detour from here (the zone you're in and the zones the route is in)
-- (completionist: every area of the zone you're finishing, however far - the zone is done before
-- you leave it, so nothing is left to walk back for)
local function exploreNear(st)
  local map = P.MapOf(st.pos)
  local out = {}
  if not map then return out end
  local whole = P.zoneFocus and map == P.zoneFocus
  for _, a in ipairs(P.ExploreTargets(map)) do
    if not st.explored[a.key] and (whole or D.Dist(st.pos, a.point) < 600) then out[#out + 1] = a end
  end
  if P.zoneFocus and map ~= P.zoneFocus then
    for _, a in ipairs(P.ExploreTargets(P.zoneFocus)) do
      if not st.explored[a.key] and a.point.i == (st.pos and st.pos.i) then out[#out + 1] = a end
    end
  end
  return out
end
P.ExploreNear = exploreNear

-- completionist: unexplored areas the walk from a to b goes through (or nearly: a short bend through
-- the area costs less than coming back for it later). Returns the ones to take in walking order.
local PASS_NEAR = 45                   -- yards: walking this close to an area's middle uncovers it
function P.ExploreOnTheWay(st, a, b)
  if not (a and b and a.i == b.i) or not Q.WantExtra("explore") or P.dset or Q.char.noExplore then return nil end
  local d = D.Dist(a, b)
  if d < 30 then return nil end
  local seen, out = {}, {}
  for _, m in ipairs({ P.MapOf(a), P.MapOf(b) }) do
    if m and not seen[m] then
      seen[m] = true
      for _, ar in ipairs(P.ExploreTargets(m)) do
        if not st.explored[ar.key] and not P.later["explore" .. ar.key] and ar.point.i == a.i then
          local p = ar.point
          local extra = D.Dist(a, p) + D.Dist(p, b) - d
          -- how far along the walk (0-1) and how far off it
          local dx, dy = b.x - a.x, b.y - a.y
          local u = ((p.x - a.x) * dx + (p.y - a.y) * dy) / (d * d)
          if u > 0 and u < 1 then
            local off = math.abs((p.x - a.x) * dy - (p.y - a.y) * dx) / d
            if off <= PASS_NEAR then
              out[#out + 1] = { area = ar, u = u, pass = true }
            elseif extra <= math.max(40, d * 0.12) then
              out[#out + 1] = { area = ar, u = u, extra = extra }
            end
          end
        end
      end
    end
  end
  table.sort(out, function(x, y) return x.u < y.u end)
  return #out > 0 and out or nil
end

-- ------------------------------------------------------------------ route tasks
-- Things to do on the way that aren't quests: library books to pick up, bank and hand in, secrets'
-- items to loot, companions to buy ... Each provider is called with (st, level, add, travel) and calls
-- add(task, point, seconds, value) for what it has to offer; task = { key, text, short, why = {..},
-- icon, quests = {..}, apply = function(st) }. Books.lua, Secrets.lua and Collectibles.lua add them.
P.TaskProviders = P.TaskProviders or {}
-- kind (optional): a provider that is part of the secrets (Secrets.lua: "secret" - it picks its own; Books.lua:
-- "books") - in secrets mode only those run, the one of the secret you picked (or every one for "all")
P.TaskKinds = P.TaskKinds or {}
function P.AddTasks(fn, kind)
  P.TaskProviders[#P.TaskProviders + 1] = fn
  P.TaskKinds[#P.TaskProviders] = kind
end
-- pinned steps: fn(st) returns { { task = <task>, point = <point>, t = seconds there }, ... }
P.PinProviders = P.PinProviders or {}
P.PIN_NEAR = 250
function P.AddPins(fn) P.PinProviders[#P.PinProviders + 1] = fn end
P.travel = function(a, b, lv) return travel(a, b, lv) end

P.prefer, P.later = {}, {}
function P.ActionKey(a)
  if a.type == "explore" then return "explore:" .. a.area.key end
  if a.type == "task" then return "task:" .. a.task.key end
  if a.type == "fp" then return "fp:" .. a.node.id end
  if a.type == "prep" then return "prep:" .. a.prep.key end
  return a.type .. ":" .. (a.id or a.item or 0)
end

-- The next step takes you away from here (another continent, a hearth, a long walk) and there's a flight master close by you
-- don't have yet: get that flight path first (user 2026-12-23: "it is skipping telling me to get the flight path and just
-- hearth"). By its score alone it only won within some 200 yards. The one you're on your way to stays (first: this is step 1):
-- walking to it can bring the next step nearer, and it would flip back and forth. hearths: the next step is hearthed to - from
-- the flight master as well as from here, so the way back isn't lost (EverArrow chat, R-5). { an "fp" action } or nil
P.FP_NEAR, P.FP_COST, P.FP_BESIDE = 600, 90, 60                 -- yards from you; seconds it may cost at most; yards
local function beforeLeaving(st, a, first, hearths)
  local F = Q.Flight
  if not (F and a.point and st.pos) or Q.prefs.flights == false or P.Unguided() or xmodeOn() or st.inDungeon
    or (st.pos.i ~= 0 and st.pos.i ~= 1) or (P.sync and P.sync.order) then return nil end
  -- (a quest you put first comes first)
  if a.tier then return nil end
  for _, id in ipairs(a.bundle or { a.id }) do if P.prefer[id] or (P.focusSet and P.focusSet[id]) then return nil end end
  local far = a.point.i ~= st.pos.i
  -- (a flight path is next itself: only one you're about to leave for good comes before it)
  if a.type == "fp" and not (far or hearths) then return nil end
  local near = not far and D.Dist(st.pos, a.point) <= P.FP_NEAR
  local lv, best, bt = st.level, nil, nil
  for _, n in ipairs(F:Unknown(st.pos, P.FP_NEAR)) do
    local on = first and P.stickKey == "fp:" .. n.id
    local to = F.MasterPoint and F.MasterPoint(n) or n
    -- (a step right beside you, nearer than he is, still goes first)
    if on and near and D.Dist(st.pos, a.point) <= P.FP_BESIDE and D.Dist(st.pos, a.point) < D.Dist(st.pos, to) then on = false end
    if (on or not near) and not (a.node and a.node.id == n.id) and not st.fp[n.id] and not P.later["fp" .. n.id] then
      local there = travel(st.pos, to, lv) + 8
      local cost = there
      if not far and not hearths then cost = there + travel(to, a.point, lv) - travel(st.pos, a.point, lv) end
      if cost <= P.FP_COST * (on and 1.5 or 1) and (on or not bt or cost < bt) then
        best, bt = { type = "fp", node = n, point = to, t = there, score = 0 }, cost
        if on then break end
      end
    end
  end
  return best
end

-- (a failed quest - an escort who died, a timer that ran out - can't be done or handed in until you take it again)
local function failed(id) local e = QS.log[id]; return e ~= nil and e.failed == true end
-- About to leave - by boat, zeppelin, hearthstone or flight: what's finished and handed in round here goes first. By its score alone a
-- hand-in worth little (a quest far below your level, a letter to deliver) lost against every bigger reward, and you left the city it
-- belonged to with it in your bags (user 2026-12-24: "why is it routing me to org on the zepplin when I have three quests to hand in in
-- undercity and that where I was"). Seconds it may cost, there and back on your way: P.HANDIN_FAR to another continent, P.HANDIN_FLY else.
-- hearths: the next step is hearthed to, from there as well as from here. On foot: P.HANDIN_WALK, when the next step is that far off at
-- least - not when you'll be back in that town anyway, for a quest still to do. A "turnin" action or nil
P.HANDIN_FAR, P.HANDIN_FLY, P.HANDIN_WALK = 400, 120, 60        -- (coming back for it by ship is a good 900)
P.HANDIN_CITY = 600           -- to another continent, in the city you stand in (within 700 yd: the Undercity's Magic Quarter and back up is 430 on foot)
local function handInFirst(st, a, first, hearths)
  local F = Q.Flight
  if not (a.point and st.pos) or a.type == "turnin" and a.point.i == st.pos.i and D.Dist(st.pos, a.point) <= 60 or xmodeOn() or st.inDungeon
    or (st.pos.i ~= 0 and st.pos.i ~= 1) or P.focusOnly or (P.sync and P.sync.order) then return nil end
  -- (what you put first comes first)
  if a.tier then return nil end
  for _, id in ipairs(a.bundle or { a.id }) do if P.prefer[id] or (P.focusSet and P.focusSet[id]) then return nil end end
  local far, lv = a.point.i ~= st.pos.i, st.level
  local direct
  local walk = not (far or hearths or (F and F:Leg(st.pos, a.point, speed(lv), P.dset ~= nil)))
  if walk then
    direct = travel(st.pos, a.point, lv)
    if direct < P.HANDIN_WALK then return nil end
  end
  local most = far and P.HANDIN_FAR or walk and P.HANDIN_WALK or P.HANDIN_FLY
  local function backLater(p, id)
    for q, stage in pairs(st.log) do
      if stage == "obj" and q ~= id and not Q.char.skipped[q] and not failed(q) and not P.Excluded(q) and not P.ZoneOff(q) then
        local m = questMeta(q)
        local e = m and P.InLevel(q, m.info.level) and D.Nearest(p, m.enders)
        if e and e.i == p.i and D.Dist(e, p) <= TOWN then return true end
      end
    end
    return false
  end
  local best, bt
  for id, stage in ordered(st.log) do
    if stage == "ready" and id ~= a.id and not Q.char.skipped[id] and not P.later[id] and not failed(id) then
      local m = questMeta(id)
      local p = m and not QS.RepBlock(id, m.info.enders) and D.Nearest(st.pos, m.enders)
      -- (dungeon mode: another quest's only right on the way, as everywhere)
      if p and p.i == st.pos.i and not p.dungeon and not (sendsOn(id, m) and D.Dist(st.pos, p) > P.BY_THE_WAY) and not (P.dset and not P.dset[id] and D.Dist(st.pos, p) > 250) then
        local there = travel(st.pos, p, lv) + 6
        local cost = there
        -- (nearer to where you're going than to where you are: it's handed in from there)
        if not far and travel(a.point, p, lv) + 6 <= there then cost = 1e9 end
        if not hearths and cost < 1e9 then
          direct = direct or travel(st.pos, a.point, lv)
          cost = there + travel(p, a.point, lv) - direct
        end
        local on = first and P.stickKey == "turnin:" .. id
        local lim = far and D.Dist(st.pos, p) <= 700 and P.HANDIN_CITY or most
        if cost <= lim * (on and 1.5 or 1) and (on or not bt or cost < bt or cost == bt and id < best.id)
          and (not walk or there <= most and not backLater(p, id)) then
          best, bt = { type = "turnin", id = id, point = p, t = there, back = 0, score = 0 }, cost
          if on then break end
        end
      end
    end
  end
  return best
end
-- A quest giver on his own out in the field, and what you do anyway brings you to him: a quest in your log is done there, or a chain you can go on
-- with (or start nearer by) goes past him. Then he is no trip of his own yet (T-0048, Jom-jom in the Riverglades: "Been telling me to go to jom jom
-- for awhile but Twilight Missives quest chain brings us in there naturally"). With all of that done he counts like any other
P.LONE, P.BROUGHT, P.BROUGHT_LINKS, P.BROUGHT_COST = 400, 350, 8, 0.1     -- yd to the next giver; yd that count as "there"; quests of a chain ahead; of his score
local opened, openedOf
local function opensNext(id)
  if not opened or openedOf ~= D.db.qx then
    opened, openedOf = {}, D.db.qx
    local function add(pre, q) pre = math.abs(pre); opened[pre] = opened[pre] or {}; opened[pre][q] = true end
    for q, x in pairs(D.db.qx or {}) do
      for _, pre in ipairs(x[3] or {}) do add(pre, q) end
      for _, pre in ipairs(x[4] or {}) do add(pre, q) end
      if x[7] then add(q, x[7]) end
    end
  end
  return opened[id]
end
local function at(p, q, yd) return p and q and p.i == q.i and D.Dist(p, q) <= yd end
-- is quest m handed in or done by p?
local function workAt(m, p)
  if at(p, D.Nearest(p, m.enders), P.BROUGHT) then return true end
  for _, c in ordered(m.lc) do if at(p, c, P.BROUGHT) then return true end end
  return false
end
-- does quest c, or what comes after it in the same zone, bring you to p (the giver of id)?
-- (a later one with elites near it still counts when you do easy quests only: many do it with a friend, and when you don't, he waits a little longer)
local function passes(c, id, p, area)
  local seen, now = { [c] = true, [id] = true }, { c }
  for link = 0, P.BROUGHT_LINKS do
    local nxt = {}
    for _, q in ipairs(now) do
      local m = questMeta(q)
      if link == 0 or m and QS:CanEverTake(q) and not QS.done[q] and (m.info.min or 1) <= (Q.player.level or 1)
        and (not optedOut(q) or P.Excluded(q) and not Q.char.skipped[q] and not m.dungeon) and m.givers[1] and P.AreaOf(m.givers[1]) == area then
        if m and (workAt(m, p) or link > 0 and at(p, D.Nearest(p, m.givers), P.BROUGHT)) then return true end
        for n in ordered(opensNext(q)) do if not seen[n] then seen[n] = true; nxt[#nxt + 1] = n end end
      end
    end
    if #nxt == 0 then return false end
    now = nxt
  end
  return false
end
local function brought(st, cands, id, p)
  if P.dset or not (p and st.pos) or p.dungeon or P.Syncing() or P.Unguided() or picked(id) or Q.char.xmode then return false end
  local info = QS:Info(id)
  if not info or info.class or info.event or P.HasStartItem(info) then return false end
  local area = P.AreaOf(p)
  if not area then return false end
  local far = p.i == st.pos.i and D.Dist(st.pos, p) or math.huge
  if far <= P.BY_THE_WAY then return false end
  -- on his own: nobody else there has something for you, and nothing is handed in there
  for _, q in ipairs(cands) do
    local m = q ~= id and questMeta(q)
    if m and at(p, D.Nearest(p, m.givers), P.LONE) then return false end
  end
  for q, stage in ordered(st.log) do
    local m = stage == "ready" and questMeta(q)
    if m and at(p, D.Nearest(p, m.enders), P.LONE) then return false end
  end
  if P.AreaOf(st.pos) ~= area then return false end
  local function leads(q) return memo("brought", q * 1e6 + id, passes, q, id, p, area) end
  for q, stage in ordered(st.log) do
    local m = questMeta(q)
    -- (only one the route does now: not one above your levels, or a dungeon's that waits for a group)
    if m and not Q.char.skipped[q] and not P.later[q] and not failed(q) and not P.Excluded(q) and not parked(q, m, st) and not P.ZoneOff(q)
      and (P.InLevel(q, m.info.level) or picked(q)) then
      -- (one that is only still to be handed in: what comes after it)
      if leads(q) and (stage ~= "ready" or not workAt(m, p)) then return true end
    end
  end
  for _, q in ipairs(cands) do
    local m = q ~= id and not P.later[q] and questMeta(q)
    local g = m and D.Nearest(st.pos, m.givers)
    if g and P.AreaOf(g) == area and g.i == st.pos.i and D.Dist(st.pos, g) < far and not P.Excluded(q) and leads(q) then return true end
  end
  return false
end
local function bestAction(st, cands)
  local best, bestScore, second, secondScore
  local trace = P.trace
  -- (lowest level first: every quest is looked at before the first one is chosen)
  -- ("Zone by zone" the same way: the zone the route has got to is finished before the next one, not only the one you're in now)
  local lowFirst = P.LowFirst()
  local waits = (lowFirst or P.ZoneFirst()) and {} or nil
  local function offer(a, score)
    if waits and (a.type == "complete" and not a.unknown or a.type == "accept" and not a.here and not a.near) then waits[#waits + 1] = { a, score } return end
    if a.id and Q.char.forced and Q.char.forced[a.id] then score = score * 6 end
    local skip = false
    -- finish the zone you're in first (Order of your quests: "Zone by zone"; softer without it)
    if P.areaFocus and a.point and a.type ~= "fp" and a.type ~= "fly" then
      local zm = P.AreaOf(a.point)
      if zm and zm ~= P.areaFocus then score = score * (P.zoneHold or 0.12) end
    end
    -- the author's saved route: "this right after that"
    if st.lastKey and P.Hint and P.Hint(st.lastKey) == P.ActionKey(a) then score = score * 6 end
    -- right-click menu on a step: "do this next" / "skip for now"
    local key = a.node and ("fp" .. a.node.id) or a.type == "buy" and a.item and ("buy" .. a.item) or nil
    local preferred = false
    for _, id in ipairs(a.bundle or { a.id or key }) do
      if P.prefer[id] then preferred = true end
      if P.later[id] then score = score * 0.03; skip = true end
    end
    -- a class quest you were asked about (ClassPick.lua): "Do it now" goes before everything but what you put first yourself; "After this quest"
    -- the same once that one is handed in, which itself is finished first; "When I'm near" waits until the route is in its zone anyway
    local CQ = Q.ClassPick
    a.tier, a.soon = nil, nil
    if CQ and not skip and (a.type == "accept" or a.type == "complete" and not a.unknown or a.type == "turnin" or a.type == "task" and a.task.bring) then
      for _, id in ipairs(a.bundle or { a.id }) do
        local k = CQ.Of(id, st)
        if CQ.Before(id, st) then score, a.tier = 1e7 * (1 + score / (score + 1)), 0.3 break
        elseif k == "now" then score, a.tier = 1e6 * (1 + score / (score + 1)), 0.6 break
        elseif k == "near" then
          -- (you stand beside its giver: taken now, not the next time the route comes by - Order.lua)
          a.soon = a.type == "accept" and (a.here or a.near) or nil
          if a.point and st.pos and D.Dist(st.pos, a.point) > P.BY_THE_WAY and P.AreaOf(a.point) ~= P.AreaOf(st.pos) then score = score * 0.03 end
          break
        end
      end
    end
    if key and P.later[key] then score = score * 0.03 end
    -- (what you just bought for a quest: out of the mailbox with it, before anything but what you put first yourself)
    if a.type == "task" and a.task.now and not skip then score, a.tier = 1e7 * (1 + score / (score + 1)), 0.3 end
    -- the quest you focused in the tracker (and the earlier chain quests it needs) comes first, whatever
    -- else is near or worth more (user 2026-12-12: "Manually focusing a quest should truly put it first").
    -- Among its own steps the usual score decides; only a party leader's order (below) goes before it.
    -- (and "Do this next" from the guide's menu - "Put this quest first in the route" - the same way)
    local fs = P.focusSet
    local hit = preferred
    local fsHit = false
    if fs then
      if a.id and fs[a.id] then fsHit = true end
      for _, b in ipairs(a.bundle or {}) do if fs[b] then fsHit = true end end
    end
    if fsHit then hit = true end
    -- (a tier of its own: 1e12-2e12, the usual score's order kept inside it)
    if hit then score = 1e12 * (1 + score / (score + 1)) end
    -- stick to the step you're already on unless something is clearly better: re-planning as you
    -- walk must not flip you between two targets that are about as good
    if P.stick and P.stickKey and P.ActionKey(a) == P.stickKey then score = score * 1.6 end
    -- following the party leader: the leader's order decides outright - how good a step is only breaks a
    -- tie between steps at the same place in it; anything not on the leader's route waits until after
    if P.sync and P.sync.order then
      local k = syncIdx(a)
      if not k and a.point and (a.type == "accept" or a.type == "complete" or a.type == "turnin") then
        k = P.SyncSlot(a.point)
        if k then a.slotted = true end
      end
      -- (a focus of yours the leader accepted and helps with: before the leader's order)
      if fsHit and P.sync.focus then k = 0; a.slotted = nil end
      if k then score = (100000 - k) + 0.5 * (score / (score + 1)) else score = score * 1e-250 end
    end
    a.score = score
    if trace then trace[#trace + 1] = { a = a, score = score } end
    if not bestScore or score > bestScore then
      second, secondScore = best, bestScore
      best, bestScore = a, score
    elseif not secondScore or score > secondScore then
      second, secondScore = a, score
    end
  end
  local lv = st.level
  -- dungeon mode: quests of the dungeon (or their chains) still to pick up - the run waits for them
  local dPending = #P.PrepStages(st)
  for id in pairs(P.dset or {}) do
    local inf = QS:Info(id)
    -- (one you can only pick up inside doesn't hold the run up: it's got in there)
    if not st.done[id] and not st.log[id] and not Q.char.skipped[id] and inf and (inf.min or 1) <= lv and not P.InsideStart(id) then dPending = dPending + 1 end
  end
  -- every group of objectives still waiting, for the "don't walk away from them" check
  -- (bring: what a quest needs you to have with you first, QuestNeeds.lua - until then its own work waits)
  local pending, groups, bring = {}, {}, {}
  local yi = 0
  for id, stage in ordered(st.log) do
    yi = yi + 1
    if yi % 8 == 0 then maybeYield() end
    local m = stage == "obj" and not failed(id) and not Q.char.skipped[id] and not P.Excluded(id)
      and not (P.dset and not P.dset[id] and not focusQ(id)) and not P.ZoneOff(id) and not P.EscortOff(id) and questMeta(id)
    local first, at
    if m and st.open[id] and next(st.open[id]) and Q.QuestNeeds then first, at = Q.QuestNeeds.Next(id, st) end
    if first then bring[id] = { first, at }
    elseif m and m.lc and st.open[id] then
      groups[id] = groupsOf(id, m, st.open[id])
      -- (a run that waits for a group is nothing to stay near for)
      if not parked(id, m, st) then for _, g in ipairs(groups[id]) do pending[#pending + 1] = g end end
    end
  end
  -- turn-ins and objectives for quests in the (simulated) log
  for id, stage in ordered(st.log) do
    -- left out by your settings: no objectives (a finished one can still be handed in)
    local m = not Q.char.skipped[id] and not failed(id) and not ((stage ~= "ready" or Q.ClassPick and Q.ClassPick.Never(id)) and P.Excluded(id))
      and not (P.dset and not P.dset[id] and not focusQ(id) and (stage ~= "ready" or P.focusOnly))   -- dungeon mode: other quests only get handed in
      and not (stage ~= "ready" and P.ZoneOff(id))                 -- zones you turned off: hand-ins only
      and not (stage ~= "ready" and P.EscortOff(id))               -- escorts turned off: hand-ins only
      and not (stage == "ready" and QS.RepBlock(id, (QS:Info(id) or {}).enders))  -- hand-in NPC hostile to you
      and questMeta(id)
    if m then
      -- dungeon mode: every quest of the dungeon is wanted, so only the walking decides the order
      local v = (P.dset and P.dset[id]) and DVALUE or questValue(id, lv)
      -- dungeon mode: other quests are only handed in when the hand-in is right on the way
      local offTrack = false
      if stage == "ready" and P.dset and not P.dset[id] and not focusQ(id) and not P.prefer[id] then
        local pe = D.Nearest(st.pos, m.enders)
        -- (secrets mode: only the secret's own steps - no other hand-ins, even on the way; user 2026-12-13)
        offTrack = xmodeOn() or not (pe and st.pos and pe.i == st.pos.i and D.Dist(st.pos, pe) <= 250)
      end
      if stage == "ready" and sendsOn(id, m) and not (D.Dist(st.pos, D.Nearest(st.pos, m.enders)) <= P.BY_THE_WAY) then
        -- (it only sent you on: handed in when the route gets there anyway)
      elseif stage == "ready" and offTrack then
        -- (finished, its hand-in off the dungeon's way: nothing to do for it now. It used to fall through
        -- to "objectives with no known place" and fill the route with "Do <quest>" steps that never ended)
      elseif stage == "ready" then
        local p = D.Nearest(st.pos, m.enders)
        local t = travel(st.pos, p, lv) + 6
        local back = detour(pending, st.pos, p, lv)
        -- someone else's quest ends at the same NPC and its objectives are close: finish it first,
        -- then hand both in on one trip
        local same
        for _, g in ipairs(pending) do
          local m2 = questMeta(g.id)
          local e2 = m2 and D.Nearest(p, m2.enders)
          if e2 and p and e2.i == p.i and D.Dist(e2, p) <= 40 and st.pos and D.Dist(st.pos, g.centre) <= 700 then
            same = g; break
          end
        end
        if same then back = math.max(back, travel(p, same.centre, lv) * 0.9) end
        -- other quests still being done in this zone that are handed in in the same town: walking in now
        -- means walking in again for those. Finish them first and hand everything in on one trip (Brill:
        -- the Agamand Mills quest and the duskbat pelts before the hand-ins, not in between)
        local townLater = false
        if st.pos and p and p.i == st.pos.i then
          for _, g in ipairs(pending) do
            if g.id ~= id and g.centre.i == p.i and (D.Dist(st.pos, g.centre) <= PENDING or sameZone(st.pos, g.centre)) then
              local m2 = questMeta(g.id)
              -- (only quests the route will really do now: not ones above your level range)
              local doing = m2 and (P.InLevel(g.id, m2.info.level)
                or (Q.char.forced and Q.char.forced[g.id]) or P.Unguided() or leaderQ(g.id))
              local e2 = doing and D.Nearest(p, m2.enders)
              if e2 and e2.i == p.i and D.Dist(e2, p) <= TOWN then
                -- (walking in now and again later costs: here -> town -> them -> town, instead of
                -- here -> them -> town: the difference is the extra walk this hand-in causes)
                -- each objective of the group on its own: a group can hold a vendor in town and the mobs
                -- out in the fields (The Chill of Death: thread in Brill, duskbats to the north)
                for _, li in ipairs(g.lines) do
                  local c = m2.lc[li] or g.centre
                  local extra = t + travel(p, c, lv) - travel(st.pos, c, lv)
                  if extra > 30 then townLater = true; same = same or g; break end
                end
              end
            end
          end
        end
        -- a hand-in inside a dungeon (its NPC / object is in there) is part of a run of that dungeon: never
        -- a step of its own from outside. In dungeon mode for it, once every quest you can get outside is
        -- picked up, it's on the run like the dungeon's objectives; inside the dungeon, always.
        local here = D.INSTANCE_AREA[st.pos.i] or st.inDungeon
        -- (another wing of Dire Maul / Scarlet Monastery is another run: not "in here")
        local insideIt = p and p.dungeon and not (P.SameDungeon(here, p.dungeon) and P.InWing(p, st.inWing))
        local runIt = insideIt and P.dset and Q.char.dmode and dPending == 0
          and (Q.char.dmode == p.dungeon or ((D:Dungeon(Q.char.dmode) or {})[1] == (D:Dungeon(p.dungeon) or {})[1]))
        -- (the quest you focused, or put first yourself: you want it handed in, so it leads there. User 2026-12-24: "I manually set it
        -- as focus but its not setting it as focus properly" - Anthion's Old Friend, ready, handed in inside Dire Maul)
        if not insideIt or runIt or focusQ(id) or P.prefer[id] then
          -- your hearthstone is ready and set near the hand-in: count the hearth, not the walk (all done
          -- out in the fields -> hearth back to town and hand everything in)
          local viaHearth
          local hsP = st.hs
          if hsP and p and st.pos and hsP.i == p.i and D.Dist(hsP, p) <= 2 * TOWN
            and not (st.pos.i == p.i and D.Dist(st.pos, p) <= 300) then
            local th = (Q.Flight.HEARTH_T or 25) + travel(hsP, p, lv) + 6
            if th < t - 60 then t, viaHearth = th, true end
          end
          -- in that dungeon now (or right after its run): the NPC is in here with you - hand it in before you
          -- leave, it's part of the run (its spot is the entrance's, so the walk counts as a short one)
          local inHere = p and p.dungeon and not insideIt
          if inHere then t = math.min(t, 30); back = 0; townLater = false; viaHearth = nil end
          offer({ type = "turnin", id = id, point = p, t = t, back = back, viaHearth = viaHearth },
            v * 1.15 / (t + back) * (townLater and 0.08 or 1) * (inHere and 50 or 1))
        end
      elseif bring[id] then
        -- (at the same levels as its own work; worth what the quest is, for the way there and that work)
        local b = bring[id]
        if P.InLevel(id, m.info.level) or P.dset and P.dset[id] or Q.char.forced and Q.char.forced[id]
          or P.Unguided() or leaderQ(id) or focusQ(id) or Q.ClassPick and Q.ClassPick.Pulled(id) then
          local t = travel(st.pos, b[2], lv) + 60
          local lis = {}
          for li in pairs(st.open[id]) do lis[#lis + 1] = li end
          local spot = nearestIn(st.pos, m, lis)
          -- (something else is still to do where its own work is: first that, this costs the way there and back then. Else it is
          -- as near as that work: the step stands where the work would have stood. Right by it: got in passing)
          local busy, za = false, spot and P.AreaOf(spot)
          for _, g in ipairs(za and pending or {}) do
            local i2 = QS:Info(g.id)
            if g.centre and P.AreaOf(g.centre) == za and i2 and P.InLevel(g.id, i2.level) then busy = true break end
          end
          local way = t
          if t > 150 and spot then way = busy and t + travel(b[2], spot, lv) or math.min(t, travel(st.pos, spot, lv)) end
          offer({ type = "task", id = id, task = b[1], point = b[2], t = t }, v / (way + P.WorkTime(id, m, lv)))
        end
      elseif st.udone and st.udone[id] then
        -- (already planned once below: one "Do" step for it is enough)
      elseif not m.obj or not st.open[id] or not next(groups[id] or {}) then
        -- objectives the databases have no place for: never "turn in" before they are done.
        -- Point at the game's own quest waypoint when it has one, else stay put.
        local wp = (QS.log[id] and D:QuestWaypoint(id)) or nil
        local work = P.WorkTime(id, m, lv)
        local t = (wp and travel(st.pos, wp, lv) or 0) + (work > 0 and work or 120)
        -- last in line: everything with a known place comes first
        offer({ type = "complete", id = id, point = wp, bundle = { id }, parts = { { id = id, lines = {} } }, t = t,
          unknown = true }, v * 0.05 / (t + 300))
      elseif (P.InLevel(id, m.info.level) or (P.dset and P.dset[id]) or (Q.char.forced and Q.char.forced[id])
          or P.Unguided() or leaderQ(id) or focusQ(id) or Q.ClassPick and Q.ClassPick.Pulled(id))
        and not (P.dset and not P.dset[id] and not focusQ(id)) then               -- dungeon mode: only its quests (and your focus)
        local open = st.open[id]
        local totalT = linesTime(id, m, (function() local l = {} for li in pairs(open) do l[#l + 1] = li end return l end)(), open, lv)
        for _, g in ipairs(groups[id]) do
          local target = nearestIn(st.pos, m, g.lines)
          local work = linesTime(id, m, g.lines, open, lv)
          local share = math.max(0.15, work / math.max(1, totalT))
          local t = travel(st.pos, target, lv) + work
          local value = v * share
          local parts, bundle, skip = { g }, { id }, { [g] = true }
          local together = {}
          -- every other quest with objectives in the same place (or that you did together before)
          for _, g2 in ipairs(pending) do
            if g2.id ~= id and not skip[g2] then
              local close = g2.centre.i == g.centre.i and D.Dist(g2.centre, g.centre) <= BUNDLE
              local learned = not close and g2.centre.i == g.centre.i and D.Dist(g2.centre, g.centre) <= 650
                and Q.Learn and Q.Learn:Together(id, g2.id) >= 2
              local m2x = (close or learned) and questMeta(g2.id)
              -- dungeon mode: the dungeon's run waits until everything is picked up
              if m2x and P.dset and dPending > 0 and m2x.dungeon and not m.dungeon then close, learned = false, false end
              if close or learned then
                local m2 = questMeta(g2.id)
                local o2 = st.open[g2.id]
                local w2, all2 = linesTime(g2.id, m2, g2.lines, o2, lv), P.WorkTime(g2.id, m2, lv)
                value = value + questValue(g2.id, lv) * math.max(0.15, w2 / math.max(1, all2))
                -- quests of the same dungeon share one run; overlapping areas share the walking
                t = t + ((m.dungeon and m2.dungeon == m.dungeon) and 120 or w2 * 0.6)
                parts[#parts + 1] = g2
                skip[g2] = true
                if not together[g2.id] then together[g2.id] = learned and "learned" or "near"; bundle[#bundle + 1] = g2.id end
              end
            end
          end
          local back = detour(pending, st.pos, g.centre, lv, skip)
          local after = D.Nearest(g.centre, m.enders)
          local tail = travel(g.centre, after, lv) * 0.3
          -- you're standing in this area already: finish it now (walking off and coming back is
          -- exactly the back-and-forth to avoid)
          local here = st.pos and target and target.i == st.pos.i and
            (D.Dist(st.pos, target) <= 150 or D.Dist(st.pos, g.centre) <= 300)
          offer({ type = "complete", id = id, point = target, bundle = bundle, parts = parts, t = t, back = back,
            together = together, inArea = here,
            partial = #g.lines < (function() local n = 0 for _ in pairs(open) do n = n + 1 end return n end)() },
            value / (t + back + tail) * (here and 3 or 1) * (parked(id, m, st) and 1e-5 or 1) * ((P.dset and m.dungeon and dPending > 0) and 1e-6 or 1)
              * ((P.dset and P.dset[id] and not m.dungeon and sameZone(st.pos, target)) and 1.6 or 1))
        end
      end
    end
  end
  -- accepting new quests
  if st.count < QS.MaxLog() then
    for ci, id in ipairs(cands) do
      if ci % 16 == 0 then maybeYield() end
      local m = questMeta(id)
      local p, t, fromItem
      if P.HasStartItem(m.info) then
        p, t, fromItem = st.pos, 0, m.info.startItem   -- use the item right where you are
      else
        p = D.Nearest(st.pos, m.givers)
        t = travel(st.pos, p, lv)
      end
      -- its giver is inside the dungeon you're in (or just ran): take it before you leave - part of the run
      -- (its spot is the entrance's, so the walk counts as a short one)
      local inHere = p and p.dungeon and not fromItem and P.SameDungeon(D.INSTANCE_AREA[st.pos.i] or st.inDungeon, p.dungeon)
        and P.InWing(p, st.inWing)
      if inHere then t = math.min(t, 30) end
      local here = t * speed(lv) <= NEAR
      local ew = (Q.prefs.style == "speed" and 1.0) or (Q.prefs.style == "complete" and 0.15) or 0.5
      local score = P.dset and (DVALUE / (t + 5)) or (questValue(id, lv) / (t + ew * P.Effort(m) + 5))
      -- dungeon mode: picked up inside - that's part of the run, after everything outside
      -- (not when you're in there now: it's taken before you leave)
      if P.dset and dPending > 0 and not P.HasStartItem(m.info) and P.InsideStart(id) and not inHere then score = score * 1e-6 end
      -- its objectives are where you're going anyway: do them together
      local overlap
      for _, c in ordered(m.lc) do
        for _, g in ipairs(pending) do
          if g.centre.i == c.i and D.Dist(g.centre, c) <= BUNDLE then overlap = g.id; break end
        end
        if overlap then break end
      end
      if overlap then score = score * 1.4 end
      -- walking away from objectives that are waiting right here means coming back for them
      -- (counted even when its objectives overlap others waiting somewhere: an overlap far away - the
      -- dungeon's quests at the Sunken Temple - made a quest across the sea look "on the way" and the
      -- route left the chain quest you were standing next to)
      local back = (not here) and detour(pending, st.pos, p, lv) or 0
      if back > 0 then score = score * t / (t + back) end
      if here then score = score * 4 end       -- same NPC / hub: take it now
      if t * speed(lv) < 200 then score = score * 1.6 end   -- right on the way: pick it up
      if Q.prefs.order == "zone" and t < 120 then score = score * 1.5 end
      if inHere then score = score * 50 end
      -- (picked up on the way: no trip to another zone for a dungeon's quest. One that only sends you on: when you pass its giver)
      if not P.dset and (m.dungeon or m.info.dungeon) and not picked(id) and P.AreaOf(p) ~= P.AreaOf(st.pos) and t * speed(lv) > P.BY_THE_WAY then score = score * 0.03 end
      -- (asked only of one that would be chosen: it costs some work)
      if not here and score > (secondScore or 0) and brought(st, cands, id, p) then score = score * P.BROUGHT_COST end
      local pass = sendsOn(id, m) and not (p and st.pos and D.Dist(st.pos, p) <= P.BY_THE_WAY)
      if not pass then offer({ type = "accept", id = id, point = p, t = t + 5, item = fromItem, here = here, near = t * speed(lv) < 200, overlap = overlap, back = back }, score) end
    end
  end
  -- flight paths of your faction you don't have yet, close by: worth the few seconds
  do
    -- dungeon mode: things to fetch before the run (the mallet for Gahz'rilla ...)
    for _, stage in ipairs(P.PrepStages(st)) do
      local pts = stage.points()
      local best, bt
      for _, pt in ipairs(pts) do
        local t = travel(st.pos, pt, lv)
        if not bt or t < bt then best, bt = pt, t end
      end
      if best then
        local t = bt + (stage.work or 30)
        offer({ type = "prep", prep = stage, point = best, t = t }, DVALUE / (t + 5))
      end
      break                                   -- one stage at a time, in order
    end
    -- dungeon mode: picking up flight paths on the way pays off for the next legs
    -- new places: uncover the map (exploration XP, the zone's Explorer achievement)
    if Q.WantExtra("explore") and not P.dset and not Q.char.noExplore and not P.Unguided() then
      for _, ar in ipairs(exploreNear(st)) do
        local key = "explore" .. ar.key
        if not P.later[key] then
          local t = travel(st.pos, ar.point, lv) + 3
          offer({ type = "explore", area = ar, point = ar.point, t = t }, QS.QuestXP(lv, lv) * 0.8 / (t + 10))
        end
      end
    end
    -- route tasks (books, secrets, companions): not in dungeon / event mode; in secrets mode only the secrets'
    local xm = Q.char.xmode
    if xm and P.Syncing() then xm = nil end          -- (following a leader: the leader's route, no secrets mode)
    if (not P.dset or xm) and #P.TaskProviders > 0 and not P.Unguided() then
      local function add(task, point, t, value)
        if not (task and task.key and point and t and value and value > 0) then return end
        if st.tasks[task.key] or P.later["task" .. task.key] or (Q.char.noTask and Q.char.noTask[task.key]) then return end
        offer({ type = "task", task = task, point = point, t = t }, value / (t + 5))
      end
      for i, prov in ipairs(P.TaskProviders) do
        local kind = P.TaskKinds[i]
        if not xm or kind == "secret" or (kind and (xm == "all" or xm == kind)) then
          local ok, err = pcall(prov, st, lv, add, travel)
          if not ok and P.trace then P.trace[#P.trace + 1] = { err = err } end
        end
      end
    end
    -- (only this depends on "Use flight paths in the route": prep, exploring and route tasks used to go too)
    local noFly = not Q.Flight or Q.prefs.flights == false
    -- (secrets mode: no flight paths to learn either - only the secret's own steps)
    for _, n in ipairs((P.Unguided() or noFly or xmodeOn()) and {} or Q.Flight:Unknown(st.pos, P.dset and 600 or 350)) do
      if not st.fp[n.id] then
        local t = travel(st.pos, n, lv) + 8
        offer({ type = "fp", node = n, point = Q.Flight.MasterPoint and Q.Flight.MasterPoint(n) or n, t = t }, (P.dset and DVALUE * 0.5 or QS.QuestXP(lv, lv) * 0.4) / t)
      end
    end
  end
  -- gear from vendors on the way
  if P.vendorUps and Q.prefs.gear == "route" and not P.Unguided() and not xmodeOn() then   -- (secrets mode: its steps only)
    for _, u in ipairs(P.vendorUps) do
      if not st.bought[u.item] and D.Dist(st.pos, u.point) <= 260 then
        local t = travel(st.pos, u.point, lv) + 10
        offer({ type = "buy", item = u.item, npc = u.npc, point = u.point, pct = u.pct, gain = u.gain, t = t },
          u.pct / 25 * QS.QuestXP(lv, lv) / t)
      end
    end
  end
  if waits then
    -- the zone it's about: yours as long as something waits there, then the one the route has got to
    local at, zone, low = st.pos and P.AreaOf(st.pos), nil, nil
    for _, w in ipairs(waits) do
      w[4] = w[1].point and P.AreaOf(w[1].point)
      if w[4] and (w[4] == P.areaFocus or w[4] == at and zone ~= P.areaFocus) then zone = w[4] end
    end
    -- ("Skip for now": the others aren't measured against that one)
    local function off(a) for _, id in ipairs(a.bundle or { a.id }) do if P.later[id] then return true end end return false end
    for _, w in ipairs(waits) do
      w[6] = off(w[1])
      if zone and w[4] == zone and not w[6] then w[3] = levelOf(w[1]); if w[3] and (not low or w[3] < low) then low = w[3] end end
    end
    -- (the one picked there counts as much as the best of the zone would: level only sorts the zone, it doesn't make another zone look better)
    local most, top = 0, 0
    for _, w in ipairs(waits) do
      if zone and w[4] == zone then
        w[5] = lowFirst and w[2] * P.LOWER ^ math.min(P.LOWEST, (w[3] or low or 0) - (low or 0)) or w[2]
        if not w[6] then most, top = math.max(most, w[2]), math.max(top, w[5]) end
      end
    end
    local all = waits
    waits = nil
    for _, w in ipairs(all) do
      if w[5] then offer(w[1], top > 0 and w[5] * most / top or w[5])
      else offer(w[1], w[2] * (zone and zone ~= P.areaFocus and P.zoneHold or 1)) end
    end
  end
  return best, second
end

local function apply(st, a)
  st.lastKey = P.ActionKey(a)
  st.pos = a.point or st.pos
  -- still inside a dungeon: right after its run, and at its NPCs (hand-ins / pick-ups in there) until the
  -- route goes somewhere else
  local dun, wing
  if a.type == "complete" then
    for _, part in ipairs(a.parts or {}) do
      local mp = questMeta(part.id)
      if mp and mp.dungeon then dun, wing = mp.dungeon, P.WingIdx(mp.dungeon, mp.wing); break end
    end
  elseif st.inDungeon and a.point and a.point.dungeon and P.SameDungeon(a.point.dungeon, st.inDungeon)
    and P.InWing(a.point, st.inWing) then
    dun, wing = st.inDungeon, st.inWing
  elseif not a.point and st.inDungeon then
    dun, wing = st.inDungeon, st.inWing   -- (a step with no place of its own: you stay where you are)
  end
  st.inDungeon, st.inWing = dun, wing
  st.time = st.time + (a.t or 0)
  if a.type == "accept" then
    local m = questMeta(a.id)
    st.log[a.id] = (m.obj or m.objUnknown) and "obj" or "ready"
    st.open[a.id] = {}
    for li in ipairs(m.lines) do st.open[a.id][li] = 1 end
    if m.lp and m.lp[0] then st.open[a.id][0] = 1 end
    -- (parts handed out at spot 0 that you already carry - Thieves' Tools bought earlier: nothing to fetch there)
    if m.zeroParts then
      st.open[a.id] = P.OpenLines(a.id, m, true)
      if not next(st.open[a.id]) then st.log[a.id] = "ready" end
    end
    if m.dungeon then st.open[a.id] = { [0] = 1 } end      -- one run inside
    st.count = st.count + 1
  elseif a.type == "complete" then
    for _, part in ipairs(a.parts or {}) do
      local id, m = part.id, questMeta(part.id)
      local open = st.open[id]
      local k = 0
      if a.unknown then st.udone = st.udone or {}; st.udone[id] = true end
      if a.unknown or not open then
        k = m.kills
        st.open[id] = {}
      else
        for _, li in ipairs(part.lines) do
          if m.lines[li] then k = k + P.LineKills(m.lines[li], st.level, open[li]) end
          open[li] = nil
        end
        -- the quest's spot 0 is where its parts are handed out (Tools of the Trade: the tools next to
        -- Estelle Gendry): getting them there or from a vendor is the same errand
        if m.zeroParts then P.ZeroPartsDone(m, open, part.lines) end
      end
      if not next(st.open[id] or {}) then st.log[id] = "ready" end
      st.gained = (st.gained or 0) + k
      gainXP(st, k)
    end
  elseif a.type == "turnin" then
    st.log[a.id] = nil
    st.done[a.id] = true
    st.count = st.count - 1
    local gx = QS.RewardXP(a.id, st.level)
    st.gained = (st.gained or 0) + gx
    gainXP(st, gx)
  elseif a.type == "buy" then
    st.bought[a.item] = true
  elseif a.type == "fp" then
    st.fp[a.node.id] = true
  elseif a.type == "explore" then
    st.explored[a.area.key] = true
  elseif a.type == "task" then
    st.tasks[a.task.key] = true
    if a.task.apply then a.task.apply(st) end
  elseif a.type == "prep" then
    st.prep = st.prep or {}
    st.prep[a.prep.key] = true
  end
end

-- (for Order.lua: the order of the whole route)
P.sim = { state = newState, apply = apply, travel = travel, nearestIn = nearestIn, meta = questMeta, speed = speed, focus = focusQ, syncing = P.Syncing }

-- ------------------------------------------------------------------ steps
-- quests that start from an item: only when it is in your bags
-- what's in your bags (item id -> true), refreshed when the bags change: a table lookup instead of
-- hundreds of GetItemCount calls
local function scanBags()
  local C = C_Container
  if not (C and C.GetContainerNumSlots and C.GetContainerItemID) then return nil end
  local set = {}
  for bag = 0, 4 do
    for slot = 1, (C.GetContainerNumSlots(bag) or 0) do
      local id = C.GetContainerItemID(bag, slot)
      if id then set[id] = true end
    end
  end
  return set
end
function P.ItemCount(it)
  if not it then return 0 end
  return (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(it)) or (GetItemCount and GetItemCount(it)) or 0
end
function P.HasStartItem(info)
  local it = info and info.startItem
  if not it then return false end
  if P.bagSet then return P.bagSet[it] == true end
  local n = (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(it)) or (GetItemCount and GetItemCount(it)) or 0
  return n > 0
end

local function npcName(point)
  return point and point.key and D:Name(point.key) or "?"
end

-- picked up inside a dungeon: every place its giver stands is in a dungeon, or it starts from an item
-- that only drops inside one (and isn't in your bags). Returns the dungeon's area id.
local insideCache = {}
local function insideOf(keys)
  local area, any = nil, false
  for _, k in ipairs(keys or {}) do
    for _, p in ipairs(D:Points(k) or {}) do
      any = true
      if not p.dungeon then return nil end
      area = area or p.dungeon
    end
  end
  return any and area or nil
end
function P.InsideStart(id)
  local c = insideCache[id]
  if c ~= nil then return c or nil end
  local info = QS:Info(id)
  local area
  if info then
    if info.givers and #info.givers > 0 then
      area = insideOf(info.givers)
    elseif info.startItem then
      local keys = {}
      for _, src in ipairs(D:ItemSources(info.startItem) or {}) do keys[#keys + 1] = src.key end
      area = insideOf(keys)
    end
  end
  insideCache[id] = area or false
  return area
end

-- quests started by an item that drops from these mobs (so the guide can say "loot it")
local startIdx
local function startsFrom(key)
  if not startIdx then
    startIdx = {}
    for q, item in pairs(D.startItem or {}) do
      -- (not mobs an object of the item's own name pushes out - T-0031)
      for _, src in ipairs(P.ItemOnGround(item, D:ItemSources(item))) do
        if src.key:sub(1, 1) == "c" and not src.vendor then
          startIdx[src.key] = startIdx[src.key] or {}
          table.insert(startIdx[src.key], q)
        end
      end
    end
  end
  return startIdx[key]
end

local function lineNames(m, lines, id)
  local t, seen = {}, {}
  local function keepName(n) if n and not seen[n] then seen[n] = true; t[#t + 1] = n end end
  for _, li in ipairs(lines) do
    local l = m.lines[li]
    -- (an unseen counter without words of the log's: no name at all)
    if l then if id then keepName(P.LineName(id, m, li)) else keepName(l.name) end end
    if li == 0 and m.zeroParts then
      -- (the parts handed out there: Thieves' Tools)
      for _, pl in ipairs(m.lines) do if pl.part then keepName(pl.name) end end
    elseif li == 0 and not m.dungeon then keepName(m.fromGame and L["the game's quest marker"] or L["where progress was recorded"]) end
  end
  return table.concat(t, ", ")
end
local function short(a)
  if not a then return nil end
  local title = a.id and QS:Info(a.id) and QS:Info(a.id).title or ""
  if a.type == "accept" then return L("accept %s", title) end
  if a.type == "turnin" then return L("turn in %s", title) end
  if a.type == "complete" then return L("do %s", title) end
  if a.type == "buy" then return L("buy %s", D:Name("i" .. (a.item or 0))) end
  if a.type == "fp" then return L("get the flight path at %s", a.node.name) end
  if a.type == "explore" then return L("explore %s", a.area.name) end
  if a.type == "task" then return a.task.short or a.task.text end
  if a.type == "prep" then return a.prep.text end
  return a.type
end
local function mins(sec) return sec < 90 and (math.floor(sec + 0.5) .. " s") or (math.floor(sec / 60 + 0.5) .. " min") end

-- why this step, and why it beats the next best thing
local function reasons(a, alt, st)
  local why = {}
  if a.type == "complete" then
    local m = questMeta(a.id)
    if a.unknown then
      why[#why + 1] = L["No map spots for these objectives yet - left for last (the game's quest marker is used)"]
    else
      local n = #(a.bundle or {})
      if n > 1 then
        local learned
        for _, how in pairs(a.together or {}) do if how == "learned" then learned = true end end
        why[#why + 1] = L("%d quests have objectives here - done in one go", n) ..
          (learned and L[" (you did some of them together before)"] or "")
      end
      if a.partial then
        local g = a.parts[1]
        local rest = {}
        for li in pairs(st.open[a.id] or {}) do
          local found
          for _, x in ipairs(g.lines) do if x == li then found = true end end
          local n = not found and P.LineName(a.id, m, li); if n then rest[#rest + 1] = n end
        end
        local here = lineNames(m, g.lines, g.id)
        if here ~= "" then why[#why + 1] = L["Only "] .. here .. L[" here now"] ..
          (#rest > 0 and (" - " .. table.concat(rest, ", ") .. L[" is elsewhere and comes later in the route"]) or "") end
      end
      if a.inArea then why[#why + 1] = L["You're right where these objectives are - finish them before leaving"] end
      if (a.back or 0) > 20 then why[#why + 1] = L["Avoids walking away from objectives that are still waiting nearby"] end
    end
  elseif a.type == "turnin" then
    why[#why + 1] = L["Finished - hand it in while you're close"]
    if (a.back or 0) > 20 then why[#why + 1] = L["Still worth it although objectives are waiting nearby"] end
  elseif a.type == "accept" then
    if a.item then why[#why + 1] = L["You have the item that starts it"]
    elseif a.here then why[#why + 1] = L["Right here - take it before leaving"]
    elseif a.overlap then
      why[#why + 1] = L["Its objectives are where "] .. ((QS:Info(a.overlap) or {}).title or L["another quest"]) .. L[" takes you anyway"]
    end
    if P.keptTogether and P.keptTogether[a.id] then why[#why + 1] = L["Low value alone, but done together with quests in the same area"] end
    if P.keepWhy[a.id] then why[#why + 1] = P.keepWhy[a.id] end
  elseif a.type == "buy" then
    why[#why + 1] = L("%s against what you wear, on the way", Q.Gear.Points(a.gain))
  elseif a.type == "explore" then
    why[#why + 1] = a.onTheWay and L["Right on your way to the next step: uncovering it now saves walking back for it"]
      or L["An area of the map you haven't explored yet: exploration XP and the zone's Explorer achievement"]
  elseif a.type == "task" then
    for _, w in ipairs(a.task.why or {}) do why[#why + 1] = w end
  elseif a.type == "fp" then
    why[#why + 1] = L["A flight path you don't have yet, a few seconds away - later routes can fly from here"]
  end
  if a.t and a.t > 0 then why[#why + 1] = L["About "] .. mins(a.t + (a.back or 0)) end
  if P.Syncing() then
    -- following the party leader: the order is the leader's (the scores aren't XP per minute any more)
    local fs = P.sync.focus and P.focusSet
    local mine = fs and a.id and fs[a.id]
    for _, b in ipairs((fs and a.bundle) or {}) do if fs[b] then mine = true end end
    if mine then why[#why + 1] = L("Your focus - %s accepted it and comes along to help", P.sync.leader or "?")
    elseif syncIdx(a) then why[#why + 1] = L("Next on %s's route", P.sync.leader or "?")
    elseif a.slotted then why[#why + 1] = L("Yours only - on the way of %s's route, so %s waits for you here", P.sync.leader or "?", P.sync.leader or "?") end
  elseif a.saved and a.saved >= 30 then why[#why + 1] = L("In this order the route ahead takes about %s less", mins(a.saved))
  elseif alt and alt.score and a.score and a.score > 0 then
    local x = a.score / math.max(1e-6, alt.score)
    why[#why + 1] = L("Next best was to %s: %s", short(alt) or "?",
      x >= 1.05 and L("this is %.1fx more XP per minute", x) or L["about as good, this one is closer"])
  end
  return why
end

local function makeStep(a, st, alt)
  local s = { type = a.type, point = a.point, level = st.level, quests = a.bundle or { a.id }, t = a.t or 0 }
  s.why = reasons(a, alt, st)
  s.rate = a.score and a.t and a.t > 0 and a.score or nil
  if a.id and (a.type == "turnin" or a.type == "accept" or a.type == "complete") then
    s.xp, s.realXP = QS.RewardXP(a.id, st.level)
    s.money = QS.RewardMoney(a.id)
  end
  s.key = a.type .. ":" .. (a.id or a.item or 0)
  if a.type == "prep" then
    s.key, s.prep, s.quests = "prep:" .. a.prep.key, a.prep, { a.prep.quest }
    s.why = { a.prep.why }
  end
  if a.type == "task" then
    s.key, s.task, s.quests = "task:" .. a.task.key, a.task, a.task.quests or {}
  end
  -- areas the walk to this step uncovers by itself (completionist)
  if a.passes then
    s.passes = a.passes
    s.why[#s.why + 1] = L("On the way you uncover %s", table.concat(a.passes, ", "))
  end
  if a.type == "accept" and a.item then s.point = nil end
  if a.type == "accept" or a.type == "turnin" then
    local info = QS:Info(a.id)
    s.title, s.qlevel = info.title, info.level
    s.npc = npcName(a.point)
    if a.type == "accept" and a.item then s.startItem, s.npc = a.item, nil end
    if a.type == "turnin" and Q.prefs.gear ~= "off" then
      local ok, up = pcall(G.QuestUpgrade, G, a.id)
      s.upgrade = ok and up or nil
    end
  elseif a.type == "complete" then
    s.unknown = a.unknown
    local m = questMeta(a.id)
    s.dungeon = m and m.dungeonName
    s.titles = {}
    for _, id in ipairs(s.quests) do s.titles[#s.titles + 1] = QS:Info(id).title end
    -- which objectives of which quest this step is for
    s.parts, s.partial = {}, a.partial
    local mobs = {}
    for _, g in ipairs(a.parts or {}) do
      s.parts[#s.parts + 1] = { id = g.id, lines = g.lines }
      local mg = questMeta(g.id)
      for _, li in ipairs(g.lines) do
        local l = mg and mg.lines[li]
        if l then
          if l.kind == "kill" then mobs[l.key] = true end
          for _, k in ipairs(l.srcs or {}) do mobs[k] = true end
        end
      end
      if mg then s.partText = s.partText or {}; local n = lineNames(mg, g.lines, g.id); s.partText[g.id] = n ~= "" and n or nil end
    end
    -- quests that start from an item those mobs drop: "loot X - it starts Y"
    for key in pairs(mobs) do
      for _, q in ipairs(startsFrom(key) or {}) do
        if not QS.done[q] and not QS.log[q] and QS:Info(q) then
          s.drops = s.drops or {}
          s.drops[#s.drops + 1] = { item = D.startItem[q], quest = q }
        end
      end
    end
  elseif a.type == "buy" then
    s.item, s.npc, s.pct, s.gain = a.item, D:Name("c" .. a.npc), a.pct, a.gain
  elseif a.type == "fp" then
    s.node, s.npc = a.node, a.node.name
    s.key = "fp:" .. a.node.id
  elseif a.type == "explore" then
    s.area = a.area
    s.key = "explore:" .. a.area.key
  end
  return s
end

-- ------------------------------------------------------------------ zones
-- the zone map a point is in (cached on the point)
function P.MapOf(p)
  if not p then return end
  local m = D:MapPos(p)
  return m
end
-- the zone a place is in, for "the zone you're in first": by the real borders (ForeverDB) where they are known, as maps overlap near a border;
-- in the water the shore next to it. A number (area), "m" and the map where there are no borders, nil when nobody knows. Kept on the place
function P.AreaOf(p)
  if not p then return end
  if p._za ~= nil then return p._za or nil end
  local z = p.i and p.x and p.y and D:ZoneAt(p.i, p.x, p.y)
  if z == 0 then
    for _, r in ipairs({ 100, 250, 450 }) do
      for k = 0, 7 do
        local n = D:ZoneAt(p.i, p.x + r * math.cos(k * math.pi / 4), p.y + r * math.sin(k * math.pi / 4))
        if n and n ~= 0 then z = n break end
      end
      if z ~= 0 then break end
    end
    if z == 0 then z = nil end
  elseif not z then
    local m = P.MapOf(p)
    z = m and "m" .. m or nil
  end
  p._za = z or false
  return z
end
-- the zone a quest is picked up in (its first giver), else where its objectives are
function P.QuestZone(id)
  local m = questMeta(id)
  if not m then return end
  local g = m.givers and m.givers[1]
  if g then return P.MapOf(g) end
  for li, c in pairs(m.lc or {}) do return P.MapOf(c) end
end
function P.ZoneOff(id)
  local off = Q.char.zoneOff
  if not (off and next(off)) or (P.dset and P.dset[id]) or leaderQ(id) or focusQ(id) then return false end
  local z = P.QuestZone(id)
  return z and off[z] or false
end

-- ------------------------------------------------------------------ dungeons
-- which dungeon a quest is for: its quest sort, or objectives that only exist inside one
local dqCache = {}
local function keyDungeon(key)
  local pts = D:Points(key)
  return pts[1] and pts[1].dungeon or nil
end
function P.QuestDungeon(id)
  local c = dqCache[id]
  if c ~= nil then return c or nil end
  if Q.Dungeons and Q.Dungeons.Extras then Q.Dungeons.Extras() end
  local info = QS:Info(id)
  local x = (info and info.x) or D:QuestExtra(id) or {}
  local a = info and info.dungeon
  if a and (D.RAID_AREA[a] or not D:Dungeon(a)) then a = nil end
  if not a then
    for _, cId in ipairs(x[8] or {}) do a = a or keyDungeon("c" .. cId) end
    for _, o in ipairs(x[9] or {}) do a = a or keyDungeon("o" .. o) end
    for _, it in ipairs(x[10] or {}) do
      if a then break end
      -- (as the route sees it: a dungeon-only drop with a vendor / outdoor drops for it doesn't make it a dungeon quest)
      local srcs = P.OutdoorSources(D:ItemSources(it))
      if srcs[1] and not srcs[1].vendor then a = keyDungeon(srcs[1].key) end
    end
    -- WoW Forever's newest dungeons (Questicus Maps' boss lists): a quest to kill one of their bosses
    if not a and Q.Dungeons and Q.Dungeons.bossArea then
      for _, cId in ipairs(x[8] or {}) do a = a or Q.Dungeons.bossArea[cId] end
    end
    if a and D.RAID_AREA[a] then a = nil end
  end
  dqCache[id] = a or false
  return a
end
-- dungeon area -> quests of it this character can do (built once per quest pool)
function P.DungeonIndex(breathe)
  if P.dIdx and P.dIdxPool == QS.pool then return P.dIdx end
  if Q.Dungeons and Q.Dungeons.Extras then Q.Dungeons.Extras() end
  local idx, pool = {}, QS.pool
  for _, id in ipairs(pool or {}) do
    if breathe then breathe() end
    local a = P.QuestDungeon(id)
    if a then idx[a] = idx[a] or {}; table.insert(idx[a], id) end
  end
  P.dIdx, P.dIdxPool = idx, pool
  return idx
end
-- things to fetch before a dungeon run, for one of its quests. Each stage is done when you carry
-- its item (or a later stage's). points() = where to go.
local function hasItem(it)
  if P.bagSet then return P.bagSet[it] == true end
  local n = (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(it)) or (GetItemCount and GetItemCount(it)) or 0
  return n > 0
end
P.DUNGEON_PREP = {
  -- Gahz'rilla (2770): the Mallet of Zul'Farrak rings the gong that summons him
  { quest = 2770, stages = {
    { key = "zf-mallet-1", has = { 9241, 9240 }, work = 60,
      text = L["Kill Qiaga the Keeper (Jintha'Alor, The Hinterlands) for the Sacred Mallet"],
      why = L["Gahz'rilla only comes when you ring the gong in Zul'Farrak with the Mallet of Zul'Farrak: it starts as the Sacred Mallet Qiaga the Keeper drops"],
      points = function() return D:Points("c7996") end },
    { key = "zf-mallet-2", has = { 9240 }, work = 15,
      text = L["Use the Sacred Mallet at the altar of Jintha'Alor (59, 77) - it becomes the Mallet of Zul'Farrak"],
      why = L["The Mallet of Zul'Farrak rings the gong that summons Gahz'rilla"],
      points = function()
        local i, x, y = D:WorldPos(1425, 0.59, 0.77)
        if i then return { { i = i, x = x, y = y, key = "altar" } } end
        local q = D:Points("c7996")[1]          -- the altar is at the top of Jintha'Alor, by Qiaga
        return q and { q } or {}
      end },
  } },
}
-- the stages still to do in dungeon mode (in order), for quests of the dungeon you haven't done
function P.PrepStages(st)
  local out = {}
  if not P.dset then return out end
  for _, pr in ipairs(P.DUNGEON_PREP) do
    if P.dset[pr.quest] and not (st and st.done and st.done[pr.quest]) and not QS.done[pr.quest] then
      local laterHave = false
      for k = #pr.stages, 1, -1 do
        local stg = pr.stages[k]
        local have = laterHave
        for _, it in ipairs(stg.has) do if hasItem(it) then have = true end end
        if st and st.prep and st.prep[stg.key] then have = true end
        if have then laterHave = true end
        stg.quest = pr.quest
        if not have then table.insert(out, 1, stg) end
      end
    end
  end
  return out
end

-- a quest plus the earlier chain quests it needs (not done yet), into `set`
function P.NeedChain(id, set, depth)
  set = set or {}
  depth = depth or 0
  if depth > 40 or set[id] or QS.done[id] then return set end
  local info = QS:Info(id)
  if not info then return set end
  set[id] = true
  local x = info.x
  for _, pre in ipairs(x[4] or {}) do P.NeedChain(math.abs(pre), set, depth + 1) end
  local any = (x[3] and QS.RealAny(id, x)) or nil
  if any then
    -- one of them done: nothing earlier to do. One in your log: it's part of the chain still to finish
    -- (it used to count as done here, so dungeon mode dropped the quest you were on - Larion and Muigin
    -- for the Sunken Temple - and sent you elsewhere). Else the first one the data knows.
    local done, inLog
    for _, pre in ipairs(any) do
      if QS.done[pre] then done = true; break end
      if QS.log[pre] then inLog = inLog or pre end
    end
    if not done then
      if inLog then P.NeedChain(inLog, set, depth + 1)
      else
        local pre = QS.OneOf(any)
        if pre then P.NeedChain(pre, set, depth + 1) end
      end
    end
  end
  return set
end

-- a quest you handed in goes on under the same name: the part you have, or can pick up now (nil: over, or not handed in yet)
function P.NextPart(id)
  local name, cur = (D:Quest(id) or {})[1], id
  for _ = 1, 10 do
    if not name or not QS.done[cur] then return nil end
    local nx = (D:QuestExtra(cur) or {})[7]
    if not nx or nx == id or (D:Quest(nx) or {})[1] ~= name then return nil end
    if not QS.done[nx] then return QS:Info(nx) and (QS.log[nx] or QS:Available(nx)) and nx or nil end
    cur = nx
  end
end

-- every quest still to do for a dungeon, plus the chain quests that unlock them
-- Only this dungeon's quests and what leads up to them outside: a quest that takes you into another dungeon isn't part of it, and
-- neither is what comes after it (user 2026-12-24, Anthion's Old Friend listed under Stratholme: "isn't even a stratholme quest
-- its in diremual"). Once that one is done, the rest of its chain is in.
function P.DungeonTargets(area, wingName)
  local set, bad = {}, {}
  local home = (D:Dungeon(area) or {})[1]
  local function away(a) return a and a ~= area and (D:Dungeon(a) or {})[1] ~= home end
  local function elsewhere(id, info)
    local e = QS.log[id]
    if not (e and e.complete) and away(P.QuestDungeon(id)) then return true end
    if not e and not P.HasStartItem(info) and away(P.InsideStart(id)) then return true end
    return away(insideOf(info.enders)) or false
  end
  local add, order                             -- what one quest of the dungeon brings along: all of it or nothing
  local function need(id, depth)
    if depth > 40 or set[id] or QS.done[id] or add[id] then return true end
    -- (in your log: whatever came before is behind you, and this one is yours to do in there)
    local mine = depth == 0 and QS.log[id] ~= nil
    if bad[id] and not mine then return false end
    local info = QS:Info(id)
    if not info then return true end
    if not mine and elsewhere(id, info) then bad[id] = true; return false end
    local from = #order
    add[id] = true; order[from + 1] = id
    local x, ok = info.x, true
    for _, pre in ipairs(x[4] or {}) do if not need(math.abs(pre), depth + 1) then ok = false end end
    local any = (x[3] and QS.RealAny(id, x)) or nil
    if any then
      -- one of them done: nothing earlier to do. One in your log: it's part of the chain still to finish
      -- (it used to count as done here, so dungeon mode dropped the quest you were on - Larion and Muigin
      -- for the Sunken Temple - and sent you elsewhere). Else the first one the data knows.
      local done, inLog
      for _, pre in ipairs(any) do
        if QS.done[pre] then done = true; break end
        if QS.log[pre] then inLog = inLog or pre end
      end
      if not done then
        if inLog then if not need(inLog, depth + 1) then ok = false end
        else
          local tried, one
          for _, pre in ipairs(any) do
            if QS:Info(pre) then tried = true; if need(pre, depth + 1) then one = true; break end end
          end
          if tried and not one then ok = false end
        end
      end
    end
    if not ok and not mine then
      for i = #order, from + 1, -1 do add[order[i]] = nil; order[i] = nil end
      bad[id] = true
      return false
    end
    return true
  end
  -- one wing of Scarlet Monastery / Dire Maul (dungeon mode for it): only that wing's quests (and those
  -- done in no wing in particular)
  local DG = Q.Dungeons
  local wing = (wingName == nil) and Q.char.dmode == area and Q.char.dwing or wingName or nil
  local inst = wing and DG and DG.InstanceOf(area)
  local wg
  for _, x in ipairs(inst and DG.Wings(inst) or {}) do if x.short == wing then wg = x end end
  -- the same dungeon can have two area ids (its zone and its instance): both lists
  local d = D:Dungeon(area)
  for a, ids in pairs(P.DungeonIndex()) do
    local da = D:Dungeon(a)
    if a == area or (d and da and da[1] == d[1]) then
      for _, id in ipairs(ids) do
        local ws = wg and DG.WingsOfQuest(inst, id)
        if not ws or ws[wg.idx] then
          add, order = {}, {}
          if need(id, 0) then for q in pairs(add) do set[q] = true end end
          -- (a quest that goes on in parts under the same name after this one is handed in - Hidden Enemies: back to Neeru, then to Thrall
          -- once more - isn't over for you: the part you're on belongs to the dungeon too. User 2026-12-24: "hidden enemies in not
          -- entirely done but it stopped tracking it in the dungeon group on the last step")
          local part = P.NextPart(id)
          if part and not set[part] and not Q.char.skipped[part] and not elsewhere(part, QS:Info(part)) then set[part] = true end
        end
      end
    end
  end
  return set
end
function P:DungeonMode(area, wing)
  Q.char.dmode = area
  Q.char.dwing = area and wing or nil
  -- (the dungeon the toggle turns back on: the title bar's button, the guide's portal right-click)
  if area then Q.char.lastDmode = { area = area, wing = wing } end
  -- (a farm goes on after the dungeon: that is what you run it for)
  if area then Q.char.emode = nil; Q.char.xmode = nil; Q.char.gmode = nil; Q.Arrow.PickedMode() end
  if area and Q.RunGuide then Q.RunGuide.Chosen(area) end
  forgetAll()
  P:Reset()
  if QS.pool then QS:BuildPool() end
  P:BuildAsync()
  Q:Send("QC_DMODE_CHANGED", area)
end
-- event mode (Events.lua) changed: rebuild everything the same way
function P:ModeChanged()
  forgetAll()
  P:Reset()
  if QS.pool then QS:BuildPool() end
  P:BuildAsync()
end

-- Unguided mode (Options > Questing, /qc unguided): the route only finishes and hands in the quests you
-- already have - no pick-ups, explore steps, route tasks or vendor stops (dungeon mode keeps its own route)
-- what lies beside the way (Your guide): exploring the whole zone, library books, secrets, vendor companions
function Q.WantExtra(key)
  local pr = Q.prefs
  if not pr then return false end
  return pr[key] == true
end

-- (the route paused - the guide's pause button, /qc pause: no route at all until you go on, whatever the mode -
-- P:Build makes an empty one; EverArrow waits for what you pick yourself, Arrow.lua. Ticket T-0011: unguided still routed,
-- watched quests and redrew the map, which is not a pause)
function P.Paused() return Q.char and Q.char.paused == true and not P.Syncing() or false end
P.PAUSED = {}                           -- (the route while paused: always this one empty table)
-- nothing is routed on purpose: paused, or the level 60 menu waits for your choice (Today.lua)
function P.Idle() return P.Paused() or (Q.Today ~= nil and Q.Today.On()) end
function P.Unguided()
  if P.Paused() then return true end
  return Q.prefs and Q.prefs.unguided == true and not Q.char.dmode and not Q.char.emode and not Q.char.xmode and not P.Syncing()
    and not (Q.char.farm and Q.Farm and Q.Farm.On()) or false
end
function P.SetPaused(on)
  -- (following a party leader's route: the leader's order goes on - stop following first)
  if on and P.Syncing() then
    Q:Print(L("You follow %s's route - stop following first (/qc sync) to pause it.", P.sync.leader or "?"))
    return
  end
  Q.char.paused = on and true or nil
  if on and Q.Arrow then Q.Arrow.Pressed() end
  Q:Print(on and L["Route paused: Questicus and EverArrow lead nowhere until you pick something yourself: a quest, a map pin or a /way. Press pause again (or /qc pause) to go on."]
    or L["Route going on."])
  Q:Send("QC_PREFS_CHANGED")
end
Q:Command("pause", "pause the route / go on: while paused Questicus and EverArrow lead nowhere until you pick something yourself", function()
  P.SetPaused(not P.Paused())
end)
Q:Command("unguided", "unguided mode on / off: only your current quests, no pick-ups", function()
  -- (the mode My quests on / off - Modes.lua)
  Q.Modes.Mine(Q.prefs.unguided ~= true, nil, true)
end)

-- a dungeon's run is one step: hand-ins and pick-ups at NPCs inside that dungeon (Maur Grimtotem's body in
-- Ragefire Chasm) right before or after the run are done on the run, not steps of their own (user 2026-12-14:
-- "If its inside the dungeon then it should be in the dungeon step"). The run step keeps them in s.inside
-- ({ step, before }), its time includes theirs, s.allQuests = every quest it's about (in order).
local function runDungeon(s)
  if not (s and s.type == "complete") then return nil end
  for _, id in ipairs(s.quests or {}) do
    local m = P.Meta(id)
    if m and m.dungeon then return m.dungeon, P.WingIdx(m.dungeon, m.wing) end
  end
end
local function insideOf(s, dun, wing)
  return s and (s.type == "accept" or s.type == "turnin") and not s.startItem and not s.inside
    and not s.lib and s.point and s.point.dungeon and P.SameDungeon(s.point.dungeon, dun) and P.InWing(s.point, wing) or false
end
function P.FoldRuns(steps)
  local n = #steps
  local folded = {}
  for k = 1, n do
    local s = steps[k]
    local dun, wing
    if not folded[k] then dun, wing = runDungeon(s) end
    if dun then
      local before, after = {}, {}
      local j = k - 1
      while j >= 1 and not folded[j] and insideOf(steps[j], dun, wing) do table.insert(before, 1, j); j = j - 1 end
      j = k + 1
      while j <= n and not folded[j] and insideOf(steps[j], dun, wing) do after[#after + 1] = j; j = j + 1 end
      if #before > 0 or #after > 0 then
        s.inside = {}
        local all, seen = {}, {}
        local function addQ(list) for _, q in ipairs(list or {}) do if not seen[q] then seen[q] = true; all[#all + 1] = q end end end
        for _, b in ipairs(before) do
          folded[b] = true
          s.inside[#s.inside + 1] = { step = steps[b], before = true }
          s.t = (s.t or 0) + (steps[b].t or 0)
          addQ(steps[b].quests)
        end
        addQ(s.quests)
        for _, b in ipairs(after) do
          folded[b] = true
          s.inside[#s.inside + 1] = { step = steps[b], before = false }
          s.t = (s.t or 0) + (steps[b].t or 0)
          addQ(steps[b].quests)
        end
        s.allQuests = all
      end
    end
  end
  if not next(folded) then return steps end
  local out = {}
  for k = 1, n do if not folded[k] then out[#out + 1] = steps[k] end end
  return out
end
-- the hand-in / pick-up inside a run step that comes first (the arrow goes there before the run's objectives)
function P.FirstInside(s)
  for _, part in ipairs(s and s.inside or {}) do
    if part.before then return part.step end
  end
end
-- every quest a step is about (a run step: its hand-ins and pick-ups inside too)
function P.StepQuests(s)
  return s and (s.allQuests or s.quests) or {}
end

function P:Build()
  P.goalSet = nil
  if not (D:Ready() and QS.pool) then return end
  -- paused (the guide's pause button, /qc pause): Questicus leads nowhere - no route, nothing handed to EverArrow
  -- (it waits for what you pick), your quest tracker's quests and the map left as they are (ticket T-0011)
  if P.Idle() then
    if P.co and coroutine.running() ~= P.co then P.co = nil end
    B = nil
    P.dset = nil
    P.prevStep = nil                    -- (no "Last step" line while paused)
    if Q.Library then Q.Library.leading, Q.Library.onRoute = nil, nil end
    -- (one shared empty route: builds while paused - a faction / skill change, a window - change nothing,
    -- so nothing redraws for them)
    if #P.PAUSED > 0 then wipe(P.PAUSED) end
    -- (paused at the menu, or going on to it: the same empty route, but the guide shows something else)
    local why = P.Paused() and "paused" or "menu"
    if P.steps ~= P.PAUSED or P.idleWhy ~= why then
      P.idleWhy = why
      P.steps = P.PAUSED
      P:LogFirst(P.steps)
      Q:Send("QC_PLAN_UPDATED", P.steps)
    end
    return P.steps
  end
  -- inside a dungeon: the run, step by step (Run.lua)
  local run = Q.RunGuide and Q.RunGuide.Steps()
  if run then
    if P.co and coroutine.running() ~= P.co then P.co = nil end
    B = nil
    P.dset, P.prevStep = nil, nil
    local sig = {}
    for k, s in ipairs(run) do sig[k] = s.key .. s.task.text .. table.concat(s.task.lines, "|") .. (s.point and (math.floor(s.point.x) .. "," .. math.floor(s.point.y)) or "") end
    sig[#sig + 1] = run[1].run.name .. run[1].run.dead
    sig = table.concat(sig, "\n")
    if P.steps ~= P.runSteps or P.runSig ~= sig then
      P.runSteps, P.runSig, P.steps = run, sig, run
      Q:Send("QC_PLAN_UPDATED", P.steps)
    end
    return P.steps
  end
  -- grind mode (Grind.lua): the loop round its mobs is the whole route
  local grind = Q.Grind and Q.Grind.Steps()
  if grind then
    if Q.Library then Q.Library.leading, Q.Library.onRoute = nil, nil end
    if P.co and coroutine.running() ~= P.co then P.co = nil end
    B = nil
    P.dset = nil
    P.prevStep = nil
    P.xpPerSec = Q.player.level < 60 and (Q.char.gmode.xph or 0) > 0 and Q.char.gmode.xph / 3600 or nil
    -- (the same stops as before: nothing changed, nothing redraws)
    local same = P.grindSteps and P.steps == P.grindSteps and #grind == #P.steps
    for k, s in ipairs(same and grind or {}) do if P.steps[k].key ~= s.key or P.steps[k].point.x ~= s.point.x then same = false end end
    if not same then
      P.grindSteps = grind
      P.steps = grind                   -- (not in the route log: every stop would push the quest steps out of it)
      Q:Send("QC_PLAN_UPDATED", P.steps)
    end
    return P.steps
  end
  -- farming Reals or a reputation (Farm.lua): its places are the route (its quests: P.dset below)
  local farm = Q.Farm and Q.Farm.Steps()
  if farm then
    if Q.Library then Q.Library.leading, Q.Library.onRoute = nil, nil end
    if P.co and coroutine.running() ~= P.co then P.co = nil end
    B = nil
    P.dset, P.prevStep = nil, nil
    local sig = {}
    for k, s in ipairs(farm) do sig[k] = s.key .. s.task.text .. table.concat(s.task.lines or {}, "|") .. (s.point and (math.floor(s.point.x) .. "," .. math.floor(s.point.y)) or "") end
    sig = table.concat(sig, "\n")
    if P.steps ~= P.farmSteps or P.farmSig ~= sig then
      P.farmSteps, P.farmSig, P.steps = farm, sig, farm
      Q:Send("QC_PLAN_UPDATED", P.steps)
    end
    return P.steps
  end
  if P.co and coroutine.running() ~= P.co then P.co = nil end   -- a direct build replaces a sliced one
  local t0 = debugprofilestop and debugprofilestop() or 0
  K = Q.Learn and Q.Learn:TimeScale() or 1
  B = {}
  -- the zone to finish first
  -- ("Zone by zone" holds you there firmly; otherwise the zone you're in still comes first, more softly: its quests
  -- before you move on, as long as it has some worth doing - going back and forth between two zones helps nobody)
  P.zoneFocus, P.areaFocus, P.zoneHold = nil, nil, nil
  local firm = Q.prefs.order == "zone" or Q.prefs.order == "low"
  if not Q.char.dmode and not Q.char.emode and not Q.char.xmode and not P.Unguided() and not P.Syncing() then
    local here = P.Here and P.Here()
    -- same lookup as the route's points, so they compare (the game's own map can be a sub-zone)
    P.zoneFocus = (here and P.MapOf(here)) or (C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player"))
    P.areaFocus = here and P.AreaOf(here)
    P.zoneHold = firm and 0.12 or 0.3
  end
  P.dset = nil
  if Q.char.dmode and not P.Syncing() then
    P.dset = P.DungeonTargets(Q.char.dmode)
    if not next(P.dset) then
      local d = D:Dungeon(Q.char.dmode)
      local dn = d and d[1] and (Q.char.dwing and (d[1] .. " - " .. Q.char.dwing) or d[1])
      Q:Print(L("dungeon mode: no quest for %s left to do right now - back to the normal route", dn or L["the dungeon"]))
      Q.char.dmode = nil
      Q.char.dwing = nil
      P.dset = nil
      forgetAll()
    end
  end
  -- farming a reputation with its quests: only those
  if not P.dset and Q.Farm then P.dset = Q.Farm.set end
  -- event mode: every quest of that event you can still do, at any level you can take it
  if not P.dset and Q.char.emode and not P.Syncing() and Q.Events then
    P.dset = Q.Events.Targets(Q.char.emode)
    if not next(P.dset) then
      Q:Print(L("event mode: every quest of %s you can do is done - back to the normal route", Q.Events.Name(Q.char.emode)))
      Q.char.emode = nil
      P.dset = nil
      forgetAll()
    end
  end
  -- secrets mode (Secrets.lua): the secret quests you can still do (and the chains to them), at any level you
  -- can take them, plus the secrets' steps that aren't quests (route tasks)
  if not P.dset and Q.char.xmode and not P.Syncing() and Q.Secrets and Q.Secrets.Targets then
    P.dset = Q.Secrets.Targets(Q.char.xmode)
    if not next(P.dset) and not Q.Secrets.TasksLeft(Q.char.xmode) then
      -- (every picked secret done - or only steps left the route can't take you to: a dungeon, a group - or the
      -- picked secret's next step is above your level)
      local wait = Q.Secrets.WaitLevel and Q.Secrets.WaitLevel(Q.char.xmode)
      Q:Print((wait and L("secrets mode: the next step of %s needs level %d - back to the normal route", Q.Secrets.ModeName(Q.char.xmode), wait))
        or (Q.Secrets.AllDone(Q.char.xmode) and L["secrets mode: every secret you can do right now is done - back to the normal route"])
        or L["secrets mode: nothing more the route can lead you to right now - the rest of the steps are in the Secrets window (hover the secret) - back to the normal route"])
      Q.char.xmode = nil
      P.dset = nil
      forgetAll()
      Q:Send("QC_XMODE_CHANGED", nil)
      -- (the quest pool was built with secrets mode's filters: build it again)
      Q.After(0, function() if P.ModeChanged then P:ModeChanged() end end)
    end
  end
  D.pause = nil                  -- (a build that was dropped halfway left it on)
  local st = newState()
  -- (cut: nobody knows what the route would be - Cleanup.lua)
  if not st.pos then P.steps, P.cut = {}, true; B = nil; return end      -- (B off again: a build cache left on went stale)
  P.vendorUps = nil
  if Q.prefs.gear == "route" then
    local ok, ups = pcall(G.VendorUpgrades, G, st.level, st.pos, 2500)
    P.vendorUps = ok and ups or nil
  end
  local steps = {}
  -- unguided: only the quests already in your log - nothing new to pick up
  -- the focused quest's chain (P.focusSet): worked out once per build from your log / done quests
  -- (following a leader: the focus the leader accepted for you to do while they help - Party.lua)
  local fq = (P.sync and P.sync.focus) or Q.char.focus
  -- (in your log already: just that quest - its earlier chain is behind you)
  P.focusSet = fq and ((QS.log[fq] and { [fq] = true }) or P.NeedChain(fq)) or nil
  if P.focusSet and not next(P.focusSet) then P.focusSet = nil end
  -- (looked up before it was your focus: a dungeon quest with dungeon quests off was left out then)
  for id in pairs(P.focusSet or {}) do if meta[id] == false then meta[id] = nil end end
  -- (your endgame goals: on the normal route only)
  P.goalSet = P.dset == nil and not P.Syncing() and not P.Unguided() and Q.End and Q.End.RouteSet() or nil
  for id in pairs(P.goalSet or {}) do if meta[id] == false then meta[id] = nil end end
  -- (level 60, something picked from the endgame list: only that quest and what it needs)
  P.focusOnly = nil
  if P.dset == nil and Q.Today and Q.Today.OnlyFocus() then
    -- (a focus that leads nowhere any more - done, not for you: back to the menu, not to every quest there is)
    if not P.focusSet and not (P.sync and P.sync.focus) then Q.char.focus = nil; B = nil; return P:Build() end
    P.focusOnly, P.dset, P.vendorUps = true, P.focusSet, nil
  elseif P.dset == nil and Q.Today and Q.Today.OnlyHelp() then
    P.focusOnly, P.dset, P.vendorUps = true, {}, nil       -- (a member's quest you agreed to help with: only that)
  end
  if P.focusOnly then P.goalSet = nil end
  local cands = withFocus(P.Unguided() and {} or effCut(candidates(st), st), st)
  local lastLevel = st.level
  -- the hearthstone: once per route, when it's ready by then and gets you to the step faster
  local F = Q.Flight
  local hs = F and F.Hearth and not F.HearthOff() and F:Hearth() or nil
  local hsReady = hs and F:HearthCooldown()
  local elapsed = 0
  -- pinned steps (a party member's quest by your route: "Help <name>: ..."): they come in the moment
  -- the route gets within PIN_NEAR of them
  local pins = {}
  for _, prov in ipairs(P.PinProviders) do
    local ok, list = pcall(prov, st)
    if ok and type(list) == "table" then for _, pin in ipairs(list) do pins[#pins + 1] = pin end end
  end
  local function dropPins()
    for _, pin in ipairs(pins) do
      if not pin.used and not pin.first and not P.later["task" .. pin.task.key] and pin.point and st.pos and pin.point.i == st.pos.i and #steps < P.MAX_STEPS
        and D.Dist(st.pos, pin.point) <= P.PIN_NEAR and not st.tasks[pin.task.key] then
        pin.used = true
        local a = { type = "task", task = pin.task, point = pin.point, t = travel(st.pos, pin.point, st.level) + (pin.t or 20) }
        steps[#steps + 1] = makeStep(a, st, nil)
        apply(st, a)
      end
    end
  end
  -- is the next step hearthed to? 1st: how long that takes, 2nd: how long without (nil: no hearth now, or it isn't worth it)
  local function hearthTo(a)
    if not (hs and hsReady and elapsed >= hsReady and a.point and st.pos) or #steps >= P.MAX_STEPS - 1 or D.Dist(st.pos, hs) <= 150 then return nil end
    -- (the next step is in the dungeon you're in: no hearth to it, see emit)
    if a.point.dungeon and st.inDungeon and P.SameDungeon(a.point.dungeon, st.inDungeon) and P.InWing(a.point, st.inWing) then return nil end
    local normal = travel(st.pos, a.point, st.level)
    local via = F.HEARTH_T + travel(hs, a.point, st.level)
    if via < normal - 90 or (a.viaHearth and via < normal) then return via, normal end
  end
  -- one action onto the route: the hearth, boat, flight or areas to uncover on the way there, then its step
  local function emit(a, alt)
    -- the next step is in the dungeon you're in (an NPC in there, its run): no hearth, boat or flight to it - you
    -- are there (inside, your position is the instance's, so the walk to its entrance-placed spots looks far)
    local stayIn = a.point and a.point.dungeon and st.inDungeon and P.SameDungeon(a.point.dungeon, st.inDungeon)
      and P.InWing(a.point, st.inWing)
    local via, normal = hearthTo(a)
    local before = #steps
    -- (what the way takes from where you are, and what is left for the thing itself)
    local way = a.t and a.point and (via and a.viaHearth and via or travel(st.pos, a.point, st.level))
    local work = way and math.max(0, a.t - way)
    if via then
      steps[#steps + 1] = { type = "hearth", point = st.pos, to = hs, level = st.level, quests = {}, t = F.HEARTH_T,
        key = "hearth", why = { L("Hearthing to %s saves about %s (%s instead of %s)", hs.name or L["your inn"],
          mins(normal - via), mins(via), mins(normal)) } }
      st.pos = { i = hs.i, x = hs.x, y = hs.y }
      hs = nil
    end
    -- another continent: get to the dock (flying if faster), take the boat / zeppelin
    local sp = speed(st.level)
    local cross = not stayIn and Q.Flight and a.point and st.pos and a.point.i ~= st.pos.i and Q.Flight:Cross(st.pos, a.point, sp, P.dset ~= nil)
    if cross and #steps < P.MAX_STEPS - 2 then
      local toDock = Q.Flight:Leg(st.pos, cross.from, sp, P.dset ~= nil)
      if toDock then
        steps[#steps + 1] = { type = "fly", point = toDock.from, from = toDock.from, to = toDock.to, level = st.level, quests = {},
          t = toDock.t, key = "fly:" .. toDock.to.id, npc = toDock.from.name,
          why = { cross.route.kind == "zeppelin" and L["On the way to the zeppelin: flying is faster"] or L["On the way to the boat: flying is faster"] } }
      end
      steps[#steps + 1] = { type = "boat", point = cross.from, from = cross.from, to = cross.to, route = cross.route,
        toName = cross.toName, kind = cross.route.kind, level = st.level, quests = {},
        t = cross.ride + (toDock and 0 or travel(st.pos, cross.from, st.level)),
        key = "boat:" .. cross.route.id .. ":" .. cross.to.i,
        why = { L("The next step is on another continent: take the %s to %s", L[cross.route.kind or "boat"], L[cross.toName or ""]) } }
      st.pos = cross.to
    end
    -- the way there is a flight: a step for it first
    local leg = not stayIn and Q.Flight and a.point and Q.Flight:Leg(st.pos, a.point, speed(st.level), P.dset ~= nil)
    if leg and #steps < P.MAX_STEPS - 1 then
      steps[#steps + 1] = { type = "fly", point = leg.from, from = leg.from, to = leg.to, level = st.level, quests = {},
        -- (without the walk from where you land: the next step has that)
        t = math.max(leg.fly or 0, leg.t - travel(leg.to, a.point, st.level)), key = "fly:" .. leg.to.id, npc = leg.from.name,
        why = { L("Flying saves about %s over running (%s instead of %s)", mins(leg.walk - leg.t), mins(leg.t), mins(leg.walk)) } }
    end
    -- completionist: areas of the map this walk goes through or right past. The ones a short bend
    -- reaches become steps of their own first; the ones you walk through anyway are marked explored
    -- (the step says so) - the whole zone gets uncovered on the way instead of by walking back
    local ways = a.point and a.type ~= "explore" and P.ExploreOnTheWay(st, st.pos, a.point)
    local passed = ways and work and math.max(0, way - travel(st.pos, a.point, st.level)) or 0
    if ways then
      for _, w in ipairs(ways) do
        if w.pass then
          st.explored[w.area.key] = true
          a.passes = a.passes or {}
          a.passes[#a.passes + 1] = w.area.name
        elseif #steps < P.MAX_STEPS - 1 then
          local ex = { type = "explore", area = w.area, point = w.area.point, onTheWay = true,
            t = travel(st.pos, w.area.point, st.level) + 3 }
          steps[#steps + 1] = makeStep(ex, st, nil)
          apply(st, ex)
        end
      end
      if work then a.t = travel(st.pos, a.point, st.level) + work + passed end
    end
    steps[#steps + 1] = makeStep(a, st, alt)
    -- (the hearth, the flight and the ship have steps and times of their own: this one's is from where they set you down)
    if work and #steps - 1 > before then steps[#steps].t = work + travel(leg and leg.to or st.pos, a.point, st.level) end
    for k = #steps, 1, -1 do if steps[k].counted then break end; elapsed = elapsed + (steps[k].t or 0); steps[k].counted = true end
    apply(st, a)
  end
  -- (not while following a leader - the order is theirs - nor with a pinned first step)
  local acts, order = {}, nil
  if P.Order and not P.Syncing() then
    order = { hs = hs, ups = P.vendorUps }
    for _, pin in ipairs(pins) do if pin.first then order = nil end end
  end
  local ended = false              -- (the route came to its end, or was cut off at MAX_STEPS?)
  for n = 1, P.MAX_STEPS do
    maybeYield()
    -- (not while a first pin - a party member's focus you help with - is still to come: it goes first)
    local firstDue = false
    for _, pin in ipairs(pins) do
      if pin.first and not pin.used and pin.point and st.pos and not st.tasks[pin.task.key] then firstDue = true end
    end
    if #pins > 0 and not firstDue then dropPins() end
    P.stick = (n == 1)
    st.hs = (hs and hsReady and elapsed >= hsReady) and hs or nil
    local a, alt = bestAction(st, cands)
    st.hs = nil
    P.stick = false
    -- (a pin with first = true - a party member's focus you help with: step 1 wherever it is, with the
    -- boat / flight steps there like any other step)
    local pinned
    for _, pin in ipairs(pins) do
      if pin.first and not pin.used and pin.point and st.pos and not st.tasks[pin.task.key] then
        pin.used, pinned = true, true
        a, alt = { type = "task", task = pin.task, point = pin.point, t = travel(st.pos, pin.point, st.level) + (pin.t or 20) }, nil
        break
      end
    end
    if not a then ended = true; break end
    -- about to leave: the flight path here first (not before a party member's step: that one is step 1)
    local fp = not pinned and beforeLeaving(st, a, n == 1, hearthTo(a) ~= nil)
    -- (and what's finished here handed in)
    local hand = not pinned and not fp and handInFirst(st, a, n == 1, hearthTo(a) ~= nil)
    if fp or hand then a, alt = fp or hand, nil end
    if order then P.Order.Note(acts, st, a, alt) end
    emit(a, alt)
    if a.type == "turnin" or st.level ~= lastLevel then
      cands = withFocus(P.Unguided() and {} or effCut(candidates(st), st), st)   -- new quests unlocked / new level window
      lastLevel = st.level
    else
      for i = #cands, 1, -1 do
        local id = cands[i]
        -- (a secret with several versions: taking one rules out the others)
        if st.log[id] or (Q.Secrets and Q.Secrets.QUESTS[id] and not Q.Secrets.Gate(id, st)) then table.remove(cands, i) end
      end
    end
  end
  -- the whole route's order (Order.lua): picked one by one, each step is the best from where the one before leaves you -
  -- together they can walk the same way twice. The same things in the order that costs the least walking.
  local better = order and P.Order.Best(acts, order.hs)
  if better then
    st, steps = newState(), {}
    hs, elapsed = order.hs, 0
    P.vendorUps = order.ups
    for _, pin in ipairs(pins) do pin.used = nil end
    -- ("next best was ..." only holds while it's still the order it was picked in)
    local same = true
    for u, x in ipairs(better) do
      if #steps >= P.MAX_STEPS + 20 then break end
      if #pins > 0 then dropPins() end
      local a = P.Order.Action(st, x)
      if same and x.n ~= u then same = false; a.saved = better.saved end
      if u == 1 and better.via then a.viaHearth = true end
      -- (about to leave, in this order: the flight path here first, as above - its own place further on falls away)
      local fp = beforeLeaving(st, a, u == 1, hearthTo(a) ~= nil)
      if fp then emit(fp) end
      if not (a.type == "fp" and st.fp[a.node.id]) then
        if fp then local was = a; a = P.Order.Action(st, x); a.viaHearth, a.saved = was.viaHearth, was.saved end
        emit(a, same and x.alt or nil)
      end
    end
    if #pins > 0 then dropPins() end
  end
  -- (one that only sends you on, and the route doesn't get there: not taken at all)
  do
    local ends, out = {}, {}
    for _, s in ipairs(steps) do if s.type == "turnin" then for _, id in ipairs(s.quests or {}) do ends[id] = true end end end
    for _, s in ipairs(steps) do
      local id = s.type == "accept" and s.quests and #s.quests == 1 and s.quests[1]
      local m = id and questMeta(id)
      if not (m and sendsOn(id, m) and not ends[id]) then out[#out + 1] = s end
    end
    if #out < #steps then steps = out end
  end
  if Q.Library then Q.Library.Mark(steps) end
  steps = P.FoldRuns(steps)
  -- (Dire Maul's library: by the north door, its key first - Library.lua)
  if Q.Library then Q.Library.Route(steps) end
  -- the step that just dropped off the top was done: keep it (the guide shows it, for notes)
  local old = P.steps and P.steps[1]
  if old and old.key and old.type ~= "fly" and old.type ~= "hearth" and not (old.task and (old.task.grind or old.task.run)) then
    local still = false
    for _, ns in ipairs(steps) do if ns.key == old.key then still = true; break end end
    if not still then P.prevStep = old end
  end
  P.steps = steps
  P.cut = not ended                -- (more would follow: a quest that isn't on it may still be one of the route's - Cleanup.lua)
  -- secrets mode with nothing on the route but travel (its quests aren't offered to you yet - a reputation, a
  -- dungeon): say so and go back to the normal route
  if Q.char.xmode and not P.Syncing() and not P.Paused() and Q.Secrets then
    -- (a step of the mode you skipped for now still counts: the mode stays on - not an unrelated skip)
    local real = false
    for k in pairs(P.later) do
      if (type(k) == "string" and Q.Secrets.ModeOwns(k)) or (P.dset and P.dset[k]) then real = true end
    end
    for _, s in ipairs(steps) do
      if s.type == "accept" or s.type == "complete" or s.type == "turnin" or s.type == "task" or s.type == "buy" then real = true; break end
    end
    if not real then
      Q:Print(L["secrets mode: nothing more the route can lead you to right now - the rest of the steps are in the Secrets window (hover the secret) - back to the normal route"])
      Q.char.xmode = nil
      Q:Send("QC_XMODE_CHANGED", nil)
      Q.After(0, function() if P.ModeChanged then P:ModeChanged() end end)
    end
  end
  P:LogFirst(steps)
  P.endLevel = st.level
  -- XP per second along the planned route (for "time to level")
  P.xpPerSec = (st.time > 60 and (st.gained or 0) > 0) and (st.gained / st.time) or nil
  P.buildMs = (debugprofilestop and debugprofilestop() or 0) - t0
  B = nil
  Q:Send("QC_PLAN_UPDATED", steps)
  return steps
end

-- what the first step is, and when / why it changed (for "it sent me back and forth" reports):
-- Q.char.routeLog keeps the last 40 changes; /qc routelog shows them
function P:LogFirst(steps)
  local s = steps[1]
  local real = s
  -- (the way there can be several: a hearth, a flight, a boat)
  for _, x in ipairs(steps) do
    if x.type ~= "fly" and x.type ~= "hearth" and x.type ~= "boat" and not (x.task and x.task.lib) then real = x; break end
  end
  local key = s and (s.type == "fly" and ("fly:" .. s.to.id) or s.key) or nil
  P.stickKey = real and ((real.type == "fp" or real.type == "explore" or real.type == "task" or real.type == "prep") and real.key or (real.type .. ":" .. ((real.quests and real.quests[1]) or real.item or 0))) or nil
  if key == P.lastFirst then return end
  P.lastFirst = key
  if not (s and Q.char) then return end
  Q.char.routeLog = Q.char.routeLog or {}
  local log = Q.char.routeLog
  local here = P.Here()
  local txt = Q.Guide and Q.Guide.StepText and Q.Guide.StepText(s, true) or s.type
  txt = txt:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")
  log[#log + 1] = { t = time and time() or 0, step = txt, why = s.why and s.why[1], why2 = s.why and s.why[#s.why],
    i = here and here.i, x = here and math.floor(here.x), y = here and math.floor(here.y),
    log = (function() local n = 0 for _ in pairs(QS.log) do n = n + 1 end return n end)() }
  while #log > 40 do table.remove(log, 1) end
end
Q:Command("routelog", "the last changes of your first route step and why (helps when it sends you back and forth)", function()
  local log = Q.char.routeLog or {}
  if #log == 0 then Q:Print(L["nothing logged yet"]) return end
  for i = math.max(1, #log - 9), #log do
    local e = log[i]
    Q:Print(("%s  %s  - %s"):format(date and date("%H:%M:%S", e.t) or e.t, e.step, e.why2 or e.why or ""))
  end
end)

-- replans while you play are built in slices; P:Build() itself stays immediate
local driver = Q.Worker()
driver:Hide()
driver:SetScript("OnUpdate", function(self)
  if not P.co then self:Hide(); return end
  P.sliceStart = now()
  local ok, err = coroutine.resume(P.co)
  if coroutine.status(P.co) == "dead" then
    P.co = nil
    self:Hide()
    if not ok and geterrorhandler then geterrorhandler()(err) end
  end
end)
-- the same lists without a route (collection mode), and those of the dungeons: a little a frame, after the route
local warmer = Q.Worker()
warmer:Hide()
local warm, warmAt
local function warmPause() if coroutine.running() == warm and now() - (warmAt or 0) > SLICE then coroutine.yield() end end
warmer:SetScript("OnUpdate", function(self)
  if P.co then return end
  warm = warm or coroutine.create(function() D:Warm(warmPause); P.DungeonIndex(warmPause); warmPause(); if Q.Dungeons then Q.Dungeons:List() end; warmPause(); if Q.GearLevel and Q.GearLevel.Warm then Q.GearLevel.Warm(warmPause) end end)
  warmAt = now()
  local ok, err = coroutine.resume(warm)
  if coroutine.status(warm) == "dead" then
    warm = nil
    self:Hide()
    if not ok and geterrorhandler then geterrorhandler()(err) end
  end
end)
Q:On("QC_READY", function(ok) if ok then Q.After(2.5, function() warmer:Show() end) end end)
function P:BuildAsync()
  -- collection mode doesn't guide: no route to work out (leaving it builds one right away)
  if Q.CollectOnly and Q.CollectOnly() then return end
  P.lastAsyncAt = now()
  if _G.QUESTICUS_SYNC or not coroutine then return P:Build() end
  D.pause = nil
  P.co = coroutine.create(function() D:Warm(maybeYield); P:Build() end)
  P.sliceStart = now()
  local ok, err = coroutine.resume(P.co)          -- first slice right away
  if coroutine.status(P.co) == "dead" then
    P.co = nil
    if not ok and geterrorhandler then geterrorhandler()(err) end
    return
  end
  driver:Show()
end
-- a whole replan makes megabytes of garbage, so automatic ones are at least 5 s apart (changes
-- in between are gathered into one)
local REPLAN_GAP = 5
function P:Replan(delay)
  if Q.CollectOnly and Q.CollectOnly() then return end
  -- (paused: no route to replan - going on builds it again. A route left from before - you stopped following
  -- a leader with a pause saved - goes now)
  if P.Idle() then
    if P.steps ~= P.PAUSED then P:Build() end
    return
  end
  delay = delay or 0.4
  local since = P.lastAsyncAt and ((now() - P.lastAsyncAt) / 1000) or 999   -- (now() is in ms)
  if since + delay < REPLAN_GAP then delay = REPLAN_GAP - since end
  Q.Throttle("replan", delay, function()
    -- on a flight: plan once (from where it lands), then wait for the landing
    if Q.OnTaxi() then
      if P.taxiPlanned then P.afterTaxi = true; return end
      P.taxiPlanned = true
    end
    P:BuildAsync()
  end)
end
-- walking about: the route is worked out again from where you are (user: "Route steps should update if I'm closer
-- to an objective than the step it's trying to send me to") - after 150 yd away from where it was last worked
-- out, or at once when you walk up to (40 yd) a later step's spot that is nearer than the first step's. The
-- step you're on is kept unless something is clearly better (P.stick). Not in a fight, on a flight, dead,
-- paused or while a build is under way.
P.WALK_REPLAN, P.WALK_NEAR = 150, 40
function P.WalkCheck()
  local steps = P.steps
  if not (steps and steps[1]) or steps == P.PAUSED or P.Idle() then return false end
  if (Q.CollectOnly and Q.CollectOnly()) or (Q.OnTaxi and Q.OnTaxi()) then return false end
  if (InCombatLockdown and InCombatLockdown()) or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then return false end
  if P.co then return false end                          -- (a build under way)
  -- (a step you picked in the guide - "Point the arrow here", a travel pin: kept while you go there)
  if Q.Guide and Q.Guide.focus and Q.Guide.focus ~= 1 then return false end
  local here = D:PlayerPos()
  local from = P.builtPos
  if not (here and here.i and from) then return false end
  -- on a boat / zeppelin (moving while you stand still): the ride's step stays, nothing to re-plan
  local last = P.walkLast
  P.walkLast = { i = here.i, x = here.x, y = here.y }
  -- (GetUnitSpeed can be a secret number - comparing it errors, bug job T-0033: then not known)
  local speed = GetUnitSpeed and GetUnitSpeed("player")
  if Q.Secret(speed) then speed = nil end
  if last and last.i == here.i and D.Dist(last, here) > 30 and speed == 0 then
    return false
  end
  local t1 = steps[1].type
  if (t1 == "boat" or t1 == "zeppelin") and steps[1].point and steps[1].point.i == here.i
    and D.Dist(here, steps[1].point) > P.WALK_NEAR then
    -- (walking to the dock: the ride is the step, the walk there needs no new route)
    if here.i == from.i then return false end
  end
  if here.i ~= from.i or D.Dist(here, from) >= P.WALK_REPLAN then return true end
  -- standing at a later step's spot that's nearer than the first step's
  local first = steps[1].point
  local d1 = first and first.i == here.i and D.Dist(here, first) or math.huge
  for k = 2, math.min(#steps, 6) do
    local pt = steps[k].point
    -- (a spot the route was already worked out near: same route again - once per spot)
    if pt and pt.i == here.i and D.Dist(from, pt) > P.WALK_NEAR then
      local d = D.Dist(here, pt)
      if d <= P.WALK_NEAR and d < d1 * 0.5 then return true end
    end
  end
  return false
end
do
  local f = Q.Worker()
  local acc = 0
  f:SetScript("OnUpdate", function(_, el)
    acc = acc + (el or 0)
    if acc < 2 then return end
    acc = 0
    if P.WalkCheck() then
      local h = D:PlayerPos()
      if h then P.builtPos = { i = h.i, x = h.x, y = h.y } end   -- (once per spot, the build sets it again)
      P:Replan(0)
    end
  end)
end
-- taking off: remember it (the landing always replans, so the "fly" step goes away)
Q:On("PLAYER_CONTROL_LOST", function()
  Q.After(1, function() if Q.OnTaxi() then P.wasTaxi = true end end)
end)
Q:On("PLAYER_CONTROL_GAINED", function()
  if Q.OnTaxi() then return end
  P.taxiPlanned = nil
  if P.afterTaxi or P.wasTaxi then P.afterTaxi, P.wasTaxi = nil, nil; P:Replan(0.3) end
end)
-- a flight step whose flight you're already on is done: replan from where it lands
Q:On("TAXIMAP_CLOSED", function() Q.After(1.5, function() if Q.OnTaxi() then P.wasTaxi = true; P:Replan(0.1) end end) end)

-- skip a quest for good (from the guide)
function P:SkipQuest(id)
  Q.char.skipped[id] = true
  -- (taking the focused quest - or a quest of its chain - off the route ends the focus)
  if Q.char.focus and (Q.char.focus == id or (P.focusSet and P.focusSet[id])) then
    Q.char.focus = nil
    Q:Print(L["focus off - back to the normal route"])
  end
  QS:BuildPool()
  P:BuildAsync()
end

-- a kill or a loot that only moves an objective's count (3/8 -> 4/8) doesn't change the route: replan
-- when a quest comes, goes, is done or failed, or an objective finishes (a replan is megabytes of work)
local lastLogSig
local function logSig()
  local parts = {}
  for id, e in pairs(QS.log or {}) do
    parts[#parts + 1] = id .. (e.complete and "c" or "") .. (e.failed and "f" or "")
    for i, o in ipairs(e.objectives or {}) do if o.finished then parts[#parts + 1] = id .. "o" .. i end end
  end
  table.sort(parts)
  parts[#parts + 1] = "t" .. (QS.turnins or 0)       -- every hand-in, in the log or not
  return table.concat(parts, ",")
end
Q:On("QC_QUESTS_CHANGED", function()
  local sig = logSig()
  if sig == lastLogSig then return end
  lastLogSig = sig
  P:Replan(0.2)
end)
Q:On("QC_REPLAN", function() P:Replan(0.5) end)
-- (a level up: quest data worked out for your level - elite camps for "solo only" / "easy elites" - again)
Q:On("PLAYER_LEVEL_UP", function() forgetAll(); P:Replan(1) end)
Q:On("ZONE_CHANGED_NEW_AREA", function() P:Replan(1) end)
-- a looted item can start a quest: compare the quest-starting items in the bags before / after
local startOf
Q:On("BAG_UPDATE_DELAYED", function()
  if not (Q.Data:Ready() and Q.Data.startItem) then return end
  if not startOf then
    startOf = {}
    for q, item in pairs(Q.Data.startItem) do startOf[item] = startOf[item] or q end
  end
  local prepBefore = P.dset and #P.PrepStages() or 0
  local old, new = P.bagSet or {}, scanBags()
  P.bagSet = new
  if not new then return end
  if P.dset and #P.PrepStages() ~= prepBefore then P:Replan(0.5); return end
  -- what a quest needs you to bring came, or is gone again
  if Q.QuestNeeds and Q.QuestNeeds.Changed() then P:Replan(0.5); return end
  -- a quest that puts parts together: getting / using them changes where to go next
  for id in pairs(QS.log) do
    local m = meta[id]
    if m and m.lines then
      for _, l in ipairs(m.lines) do
        if l.part then
          P.partCounts = P.partCounts or {}
          local n = P.ItemCount(l.part)
          if P.partCounts[l.part] ~= n then P.partCounts[l.part] = n; P:Replan(0.5); return end
        end
      end
    end
  end
  -- the key of a quest you take at an object (Dalson Cabinet Key -> Locked Away) came or went
  local keys = QS.KeyItemIndex()
  for item in pairs(keys) do
    if (new[item] == true) ~= (old[item] == true) then P:Replan(0.5); return end
  end
  local changed = false
  for item in pairs(new) do if startOf[item] and not old[item] and QS:Info(startOf[item]) then changed = true break end end
  if not changed then
    for item in pairs(old) do if startOf[item] and not new[item] and QS:Info(startOf[item]) then changed = true break end end
  end
  if changed then P:Replan(0.5) end
end)
Q:On("QC_READY", function() P.bagSet = scanBags() end)
-- (you joined or left a group: a dungeon's run moves up, or back to the end)
local grouped
Q:On("GROUP_ROSTER_UPDATE", function()
  local now = IsInGroup and IsInGroup() and true or false
  if grouped ~= nil and now ~= grouped and Q.ready and Q.prefs and P.steps then P:Replan(1) end
  grouped = now
end)
Q:On("QC_READY", function() grouped = IsInGroup and IsInGroup() and true or false end)
-- (a setting of the route changed: the step you're on was picked by the old ones, nothing holds on to it. Turned there and back it's the same route again)
local lastSet
Q:On("QC_PREFS_CHANGED", function()
  local set = {}
  for i, k in ipairs(Q.Modes and Q.Modes.KEYS or {}) do set[i] = tostring(Q.prefs[k]) end
  set = table.concat(set, " ") .. tostring(Q.prefs.flights) .. tostring(Q.prefs.hearth)
  if set ~= lastSet then lastSet = set; P.stickKey = nil end
  P:Reset()
  if QS.pool then QS:BuildPool() end
  P:BuildAsync()
end)
Q:On("QC_READY", function(ok)
  if ok and Q.char.surveyDone then Q.After(2, function() P:BuildAsync() end) end
end)
Q:Command("plan", "rebuild the route now", function() P:Build(); Q:Print(#(P.steps or {}) .. " steps planned") end)
Q:Command("unskip", "bring back every quest you skipped", function()
  wipe(Q.char.skipped)
  Q.char.noTask = nil
  QS:BuildPool()
  P:Build()
  Q:Print(L["skipped quests are back in the route"])
end)

-- ------------------------------------------------------------------ route snapshot (bug reports)
-- On logout / reload: where you were, your quest log with its objective counts, your level and the
-- first steps of the route, in your character's saved variables - so a route that looks wrong can be
-- rebuilt exactly as you saw it. Small (one entry, replaced each time).
Q:On("PLAYER_LOGOUT", function()
  if not Q.char then return end
  local ok = pcall(function()
    local pos = D:PlayerPos()
    local log = {}
    for id, e in pairs(QS.log or {}) do
      local o = {}
      for i, ob in ipairs(e.objectives or {}) do
        o[i] = { ob.text, ob.finished and true or false, ob.numFulfilled, ob.numRequired, ob.type }
      end
      log[id] = { c = e.complete and true or nil, o = o }
    end
    local steps = {}
    for i, s in ipairs(P.steps or {}) do
      if i > 12 then break end
      steps[i] = s.type .. ":" .. tostring(s.id or (s.quests and table.concat(s.quests, ",")) or "")
    end
    local hs = Q.Flight and Q.Flight.Hearth and Q.Flight:Hearth()
    Q.char.snap = { t = time and time(), lv = Q.player and Q.player.level, pos = pos and { pos.i, pos.x, pos.y },
      log = log, steps = steps, hs = hs and { hs.i, hs.x, hs.y, hs.name },
      hscd = Q.Flight and Q.Flight.HearthCooldown and Q.Flight:HearthCooldown() }
  end)
  if not ok then Q.char.snap = nil end
end)
