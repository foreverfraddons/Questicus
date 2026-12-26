-- Questicus flight paths: the route flies when it's faster than running.
-- Flight masters and flight times come from ForeverDB (spf.TaxiNodes / spf.TaxiPaths from Shortest
-- Path Forever, plus the client's taxi table). Which ones this character knows is read every time
-- a flight map opens. Unknown flight masters of your faction close to the route become a "get the
-- flight path" step. With auto fly on, talking to the flight master of a fly step takes the flight.
local Q = Questicus
local L = Q.L
local D = Q.Data
local F = {}
Q.Flight = F

F.version = 0
local nodes, byId, byName, paths
local onPath = {}               -- node -> some flight goes there or from there

-- ------------------------------------------------------------------ data
local function load()
  if nodes then return nodes end
  nodes, byId, byName, paths = {}, {}, {}, {}
  local db = D.db or {}
  local spf = db.spf or {}
  local function add(id, name, inst, x, y, faction)
    if not (id and name and inst and x and y) then return end
    -- leftovers in the client data ("zzOLD...", test nodes) aren't real flight masters
    local low = name:lower()
    if low:find("^zz") or low:find("test") or low:find("programmer") or low:find("%[dnt%]") then return end
    local n = byId[id]
    if not n then
      -- (the place in the client's language from ForeverDB; the English name still finds it)
      local shown = (not D.ENGLISH and D.LocalTaxi and D:LocalTaxi(id)) or name
      n = { id = id, name = shown, ename = name, i = inst, x = x, y = y, key = "taxi" .. id }
      byId[id] = n
      nodes[#nodes + 1] = n
      byName[name:lower()] = n
      byName[shown:lower()] = byName[shown:lower()] or n
      local short = name:match("^(.-),") -- "Crossroads, The Barrens" -> "crossroads"
      if short then byName[short:lower()] = byName[short:lower()] or n end
    end
    if faction and faction ~= "" and faction ~= "?" then n.faction = faction end
  end
  for id, t in pairs(spf.TaxiNodes or {}) do add(tonumber(id), t.name, t.map, t.x, t.y, t.faction) end
  -- client table: {name, continent, x, y, z, flags, Horde mount, Alliance mount}. Flags 1 = on the
  -- Alliance flight map, 2 = on the Horde map: a node on neither isn't a flight master you can use
  -- (Powderfuse Port 3274 / 3275 in Riverglades)
  for id, t in pairs(db.taxi or {}) do
    local fl = t[6] or 0
    local fa, fh = fl % 2 == 1, math.floor(fl / 2) % 2 == 1
    if (fa or fh) and not (spf.TaxiNodes and spf.TaxiNodes[id]) then
      add(id, t[1], t[2], t[3], t[4], (fa and fh) and "Neutral" or (fh and "Horde" or "Alliance"))
    end
  end
  for _, p in pairs(spf.TaxiPaths or {}) do
    local a, b = tonumber(p.from), tonumber(p.to)
    if a and b then onPath[a], onPath[b] = true, true end
    if a and b and p.seconds then
      paths[a] = paths[a] or {}
      paths[a][b] = p.seconds
    end
  end
  -- flights you took yourself, timed (QuesticusCollect.ftime, below): the real time beats the table's
  for k, e in pairs(QuesticusCollect and QuesticusCollect.ftime or {}) do
    local a, b = tostring(k):match("^(%d+)>(%d+)$")
    a, b = tonumber(a), tonumber(b)
    if a and b and type(e) == "table" and tonumber(e.s) then
      paths[a] = paths[a] or {}
      paths[a][b] = tonumber(e.s)
    end
  end
  return nodes
end
function F:Node(id) load(); return byId[id] end
function F:Nodes() return load() end

local FULL = { H = "Horde", A = "Alliance" }
-- (Nighthaven's two only fly druids, to Darnassus and Thunder Bluff)
local DRUIDS = { [62] = true, [63] = true }
local function mine(n)
  if DRUIDS[n.id] and Q.player.class ~= "DRUID" then return false end
  local f = n.faction
  local pf = Q.player.faction
  return not f or f == "Neutral" or f == pf or f == FULL[pf]
end

-- ------------------------------------------------------------------ what you know
local function known() Q.char.taxi = Q.char.taxi or {}; return Q.char.taxi end
-- (F.assume: as if you had them all, for F.Better)
function F:Known(id) return F.assume == true or Q.char and known()[id] == true end
function F:SetKnown(id)
  if not id or known()[id] then return end
  known()[id] = true
  F.Learned(id)
  F.version = F.version + 1
  F.cache = {}
end
-- what EverArrow has seen on this character's flight maps (it may have been here before Questicus; it takes ours the same way)
function F.FromEverArrow()
  local c = rawget(_G, "EverArrowChar")
  if not (Q.char and type(c) == "table" and c.taxiV == 2 and type(c.taxi) == "table") then return end
  load()
  for id, on in pairs(c.taxi) do if on == true and byId[id] then F:SetKnown(id) end end
end
Q:On("QC_READY", function() pcall(F.FromEverArrow) end)
-- EverArrow keeps who was seen where, and who found nobody (its Sightings.lua): one character that found nobody takes no
-- flight master out - several have to, and nobody may ever have seen him there (user 2026-12-23: "should not be removed
-- unless it has been marked missing by multiple characters")
local function sightings()
  local e = rawget(_G, "EverArrow")
  local s = type(e) == "table" and e.Sightings
  return s and s.Miss and s.Removed and s or nil
end
function F.Gone(n)
  local s = sightings()
  if not s or not n or F.Confirmed(n) then return false end
  local ok, gone = pcall(s.Removed, "f" .. n.id, F.MasterPoint(n))
  return ok and gone == true
end
-- one of your characters has this flight path: somebody stands there, whatever a mark says (account-wide)
function F.Learned(id)
  if Q.db then Q.db.fpOK = Q.db.fpOK or {}; Q.db.fpOK[id] = true end
  if QuesticusCollect and type(QuesticusCollect.nofp) == "table" then QuesticusCollect.nofp[id] = nil end
  local s = sightings()
  if s and s.Clear then pcall(s.Clear, "f" .. id) end
  local off = Q.char.noFP
  if off and off[id] == "auto" then off[id] = nil end
end
-- is it certain that he's there? (ForeverDB knows his spot, or one of your characters got the flight path)
function F.Confirmed(n)
  if Q.db and Q.db.fpOK and Q.db.fpOK[n.id] then return true end
  if n.fm == nil then F.MasterPoint(n) end
  return n.fm and true or false
end

-- the flight map is open: note every flight master you can fly to (and the one you stand at)
function F:ReadTaxiMap()
  -- (slots are this flight map's numbers only: a node not on it must have none - a slot left from another
  -- flight master's map could make auto-fly / the takeoff hook pick a different node here)
  for _, n in ipairs(load()) do n.slot = nil end
  local seen = 0
  if C_TaxiMap and C_TaxiMap.GetAllTaxiNodes then
    local map = (GetTaxiMapID and GetTaxiMapID()) or (C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player"))
    local ok, list = pcall(C_TaxiMap.GetAllTaxiNodes, map)
    for _, t in ipairs(ok and list or {}) do
      local n = byId[t.nodeID] or (t.name and byName[t.name:lower()])
      -- Enum.FlightPathState: 0 current, 1 reachable, 2 unreachable
      if n and (t.state == 0 or t.state == 1) then F:SetKnown(n.id); seen = seen + 1 end
      if n then n.slot = t.slotIndex end
    end
  end
  if seen == 0 and NumTaxiNodes then
    for i = 1, NumTaxiNodes() do
      local name = TaxiNodeName(i)
      local n = name and (byName[name:lower()] or byName[(name:match("^(.-),") or name):lower()])
      local tp = TaxiNodeGetType and TaxiNodeGetType(i)
      if n and (tp == "CURRENT" or tp == "REACHABLE") then F:SetKnown(n.id); seen = seen + 1 end
      if n then n.slot = i end
    end
  end
  return seen
end

-- ------------------------------------------------------------------ flight times
-- shortest flight between two known flight masters (hops only through known ones); nil = can't
function F:FlyTime(a, b)
  if a == b then return 0 end
  F.cache = F.cache or {}
  local c = F.cache[a.id]
  if not c then
    load()
    c = { [a.id] = 0 }
    local open = { a.id }
    while #open > 0 do
      table.sort(open, function(x, y) return c[x] > c[y] end)
      local u = table.remove(open)
      for v, sec in pairs(paths[u] or {}) do
        if F:Known(v) then
          local d = c[u] + sec
          if not c[v] or d < c[v] then
            if not c[v] then open[#open + 1] = v end
            c[v] = d
          end
        end
      end
    end
    F.cache[a.id] = c
  end
  local t = c[b.id]
  if t then
    -- the whole trip as players timed it (ForeverDB ftime, stops included), else its estimate (ftimeEst):
    -- the legs' sum leaves out the stops (Theramore -> Astranaar: 388 s by the legs, 606 s timed)
    local db = D.db
    local k = a.id .. ">" .. b.id
    local whole = tonumber(db and db.ftime and db.ftime[k]) or tonumber(db and db.ftimeEst and db.ftimeEst[k])
    if whole and whole > t then return whole end
    return t
  end
  -- no path data between them (WoW Forever's new flight masters): straight line at flight speed
  if a.i == b.i and not paths[a.id] and not paths[b.id] then return D.Dist(a, b) / 28 + 15 end
end

-- the few known flight masters closest to a point (the nearest isn't always the best start)
function F:NearestN(p, n)
  if not (p and Q.char) then return {} end
  if p._fnv == F.version and p._fnl then return p._fnl end
  local l = {}
  for _, x in ipairs(load()) do
    if x.i == p.i and F:Known(x.id) and mine(x) then l[#l + 1] = { x, D.Dist(p, x) } end
  end
  -- the closest few in a straight line, then by the real walk (a flight master over a cliff isn't close)
  table.sort(l, function(u, v) return u[2] < v[2] end)
  for k = 1, math.min(#l, 8) do l[k][2] = D.WalkDist(p, l[k][1]) end
  for k = #l, 9, -1 do l[k] = nil
  end
  table.sort(l, function(u, v) return u[2] < v[2] end)
  local out = {}
  for k = 1, math.min(n or 3, #l) do out[k] = l[k] end
  p._fnv, p._fnl = F.version, out
  return out
end

-- flying from a to b: { from, to, t } when it beats running (speed = yd/s on the ground).
-- Tries the 3 closest flight masters at each end; `eager` (dungeon mode) flies whenever it's any faster.
function F:Leg(a, b, speed, eager)
  if not (a and b) or a.i ~= b.i or Q.prefs.flights == false then return end
  if F.noFlyUntil and (GetTime and GetTime() or 0) < F.noFlyUntil then return end
  local walk = D.WalkDist(a, b) / speed
  if walk < (eager and 60 or 90) then return end
  local best
  for _, A in ipairs(F:NearestN(a, 3)) do
    for _, Bn in ipairs(F:NearestN(b, 3)) do
      local fa, fb = A[1], Bn[1]
      if fa ~= fb then
        local fly = F:FlyTime(fa, fb)
        if fly then
          local t = A[2] / speed + 20 + fly + Bn[2] / speed
          if not best or t < best.t then best = { from = fa, to = fb, t = t, walk = walk, fly = fly } end
        end
      end
    end
  end
  if best and best.t < walk - (eager and 5 or 30) then return best end
end

-- a flight that would be a good minute quicker than your way from a to b, only not seen on this character's flight maps: { from, to, t }
function F.Better(a, b, speed)
  if not (a and b) or a.i ~= b.i then return nil end
  a, b = { i = a.i, x = a.x, y = a.y }, { i = b.i, x = b.x, y = b.y }
  local have = F:Leg(a, b, speed)
  local cache = F.cache
  a, b = { i = a.i, x = a.x, y = a.y }, { i = b.i, x = b.x, y = b.y }     -- (new points: the nearest masters are kept on them)
  F.assume, F.cache = true, {}
  local ok, all = pcall(F.Leg, F, a, b, speed)
  F.assume, F.cache = nil, cache
  if not (ok and all) or F:Known(all.from.id) and F:Known(all.to.id) then return nil end
  if all.t > (have and have.t or all.walk) - 60 then return nil end
  return all
end

-- ------------------------------------------------------------------ boats and zeppelins
-- The ships between the continents (ForeverDB's spf.Docks has where they land; which goes where is
-- the classic network). t = typical wait + ride in seconds.
local RIDE = 230
F.ROUTES = {
  -- the Orgrimmar tower platforms (Durotar map spots, checked in game): Undercity 50.8, 13.7; Grom'gol 50.6, 12.7
  { id = "z-og-uc", kind = "zeppelin", faction = "H", a = { 1, 1360, -4632, "the zeppelin tower outside Orgrimmar (Durotar 50.8, 13.7)", map = 1411, mx = 0.508, my = 0.137 },
    b = { 0, 2062, 235, "the zeppelin tower in Tirisfal Glades (Undercity)" }, aName = "Orgrimmar", bName = "Undercity" },
  { id = "z-og-gg", kind = "zeppelin", faction = "H", a = { 1, 1318, -4658, "the zeppelin tower outside Orgrimmar (Durotar 50.6, 12.7)", map = 1411, mx = 0.506, my = 0.127 },
    b = { 0, -12407, 211, "the zeppelin tower at Grom'gol (Stranglethorn Vale)" }, aName = "Orgrimmar", bName = "Grom'gol" },
  { id = "b-bb-ra", kind = "boat", a = { 0, -14278, 582, "the docks of Booty Bay (Stranglethorn Vale)" },
    b = { 1, -1006, -3842, "the docks of Ratchet (The Barrens)" }, aName = "Booty Bay", bName = "Ratchet" },
  { id = "b-mh-th", kind = "boat", faction = "A", a = { 0, -3906, -586, "the docks of Menethil Harbor (Wetlands)" },
    b = { 1, -4017, -4741, "the docks of Theramore (Dustwallow Marsh)" }, aName = "Menethil Harbor", bName = "Theramore" },
  { id = "b-mh-au", kind = "boat", faction = "A", a = { 0, -3710, -576, "the docks of Menethil Harbor (Wetlands)" },
    b = { 1, 6594, 759, "the docks of Auberdine (Darkshore)" }, aName = "Menethil Harbor", bName = "Auberdine" },
}
local function dockPt(d, r)
  local p = { i = d[1], x = d[2], y = d[3], place = d[4], dock = r.id }
  -- a map spot checked in game wins over the database's dock position
  if d.map and D.WorldPos then
    local i, x, y = D:WorldPos(d.map, d.mx, d.my)
    if i then p.i, p.x, p.y = i, x, y end
  end
  return p
end
local function docks()
  if F.docksReady then return end
  F.docksReady = true
  for _, r in ipairs(F.ROUTES) do r.A, r.B = dockPt(r.a, r), dockPt(r.b, r) end
end
for _, r in ipairs(F.ROUTES) do r.A, r.B = dockPt(r.a, r), dockPt(r.b, r) end
Q:On("QC_READY", function() F.docksReady = nil; docks() end)
local function usable(r)
  local f = Q.player and Q.player.faction
  return not r.faction or not f or r.faction == f
end
-- about how far b is from a, in yards: a straight line, on another continent by the ship your side can take (its ride as the way you would
-- run meanwhile). For picking the nearest of many; what is left is timed properly (P.NearestPoint)
function F:Rough(a, b)
  if a.i == b.i then return D.Dist(a, b) end
  local best
  for _, r in ipairs(F.ROUTES) do
    if usable(r) then
      local from, to = r.A, r.B
      if from.i ~= a.i then from, to = to, from end
      if from.i == a.i and to.i == b.i then
        local d = D.Dist(a, from) + RIDE * 7 + D.Dist(to, b)
        if not best or d < best then best = d end
      end
    end
  end
  return best or 1e6
end
-- getting from a to b on another continent: walk / fly to the best dock, take the ship, then on
-- from where it lands. { route, from, to, toName, t, ride } or nil
function F:Cross(a, b, speed, eager)
  if not (a and b) or a.i == b.i then return end
  local best
  -- (flying switched off, or not for now: other times, kept apart)
  local foot = Q.prefs.flights == false or F.noFlyUntil and (GetTime and GetTime() or 0) < F.noFlyUntil
  -- the legs to and from the docks: one dock is reached from many places, so keep them per point
  local function leg(p, q)
    local key = (q.dock or ("r" .. tostring(p.dock))) .. (eager and "e" or "") .. (foot and "f" or "") .. speed
    if not q.dock then p, q = q, p end      -- keep the cache on the place, not on the dock
    p._dk = (p._dv == F.version) and p._dk or {}
    p._dv = F.version
    local v = p._dk[key]
    if v then return v end
    -- (on foot round the mountains, as on one continent: a straight line made far cities look near the docks)
    local walk = Q.Planner.FootYd(p, q) / speed
    local l = F:Leg(p, q, speed, eager)
    v = l and math.min(l.t, walk) or walk
    p._dk[key] = v
    return v
  end
  for _, r in ipairs(F.ROUTES) do
    if usable(r) then
      for _, dir in ipairs({ { r.A, r.B, r.bName }, { r.B, r.A, r.aName } }) do
        local from, to = dir[1], dir[2]
        if from.i == a.i and to.i == b.i then
          local t = leg(a, from) + RIDE + leg(to, b)
          if not best or t < best.t then best = { route = r, from = from, to = to, toName = dir[3], t = t, ride = RIDE } end
        end
      end
    end
  end
  return best
end

-- ------------------------------------------------------------------ mage portals
-- The cities a mage of your side opens portals to: { map, the mage's own Teleport spell, name, its flight master (Darnassus:
-- down in Rut'theran Village), the city a free tram goes to, late = a mage learns this portal at 50, not at 40 }
local PORTS = {
  H = { { 1454, 3567, "Orgrimmar", 23 }, { 1458, 3563, "Undercity", 11 }, { 1456, 3566, "Thunder Bluff", 22, late = true } },
  A = { { 1453, 3561, "Stormwind City", 2, 6 }, { 1455, 3562, "Ironforge", 6, 2 }, { 1457, 3565, "Darnassus", 27, late = true } },
}
F.PORTS = PORTS
local rects = {}
local function inCity(map, p)
  local r = rects[map]
  if not r then
    local i, x1, y1 = D:WorldPos(map, 0, 0)
    local i2, x2, y2 = D:WorldPos(map, 1, 1)
    if not i or i ~= i2 then return false end
    r = { i = i, x1 = math.min(x1, x2), x2 = math.max(x1, x2), y1 = math.min(y1, y2), y2 = math.max(y1, y2) }
    rects[map] = r
  end
  return p.i == r.i and p.x >= r.x1 and p.x <= r.x2 and p.y >= r.y1 and p.y <= r.y2
end
-- (yards on foot, or in a straight line: the zeppelin tower beside the Undercity; how far you'd walk to a flight master)
F.PORT_FAR, F.PORT_NEAR, F.PORT_WALK = 1500, 1000, 3000
-- does a flight master you know, not too far from here, fly to the city's? (one the data has no routes of: perhaps - so yes)
local function connected(here, node)
  if here.i ~= node.i or not F:Known(node.id) then return false end
  for _, A in ipairs(F:NearestN(here, 3)) do
    if A[1].id ~= node.id and A[2] <= F.PORT_WALK and (F:FlyTime(A[1], node) or not paths[A[1].id]) then return true end
  end
  return false
end
-- a place in a major city that is far from here and that no flight you know leads to: { map, name, own = you're a mage
-- who can teleport there }; nil: no need of a portal
function F:Port(here, p)
  local f = Q.player and Q.player.faction
  -- (inside a dungeon: its way out isn't known here)
  if not (here and p and here.x and p.x and Q.char) or (here.i ~= 0 and here.i ~= 1) then return nil end
  for _, c in ipairs(PORTS[f] or {}) do
    if inCity(c[1], p) then
      local node, tram = F:Node(c[4]), c[5] and F:Node(c[5])
      if not node or inCity(c[1], here) or here.i == p.i and (D.Dist(here, p) < F.PORT_NEAR or D.WalkDist(here, p) < F.PORT_FAR)
        or here.i == node.i and D.Dist(here, node) < 600 or tram and here.i == tram.i and D.Dist(here, tram) < F.PORT_FAR
        or connected(here, node) then return nil end
      local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(c[1])
      local own = false
      if Q.player.class == "MAGE" and IsPlayerSpell then
        local ok, v = pcall(IsPlayerSpell, c[2])
        own = ok and not Q.Secret(v) and v == true
      end
      return { map = c[1], name = info and type(info.name) == "string" and info.name or c[3], own = own }
    end
  end
end

-- a node nobody flies from or to, with no flight master known there (the four towers of the Eastern Plaguelands): nothing to learn
local function idle(n) return next(onPath) ~= nil and not onPath[n.id] and not F.Confirmed(n) end
-- every flight master of your side: { node, known }
function F:All()
  local out = {}
  for _, n in ipairs(load()) do if mine(n) and (F:Known(n.id) or not F.Gone(n) and not idle(n)) then out[#out + 1] = { n = n, known = F:Known(n.id) } end end
  return out
end
-- unknown flight masters of your faction near a point (for "get the flight path")
function F:Unknown(p, radius)
  local out = {}
  if not (p and Q.char) then return out end
  for _, n in ipairs(load()) do
    if n.i == p.i and not F:Known(n.id) and mine(n) and not (Q.char.noFP and Q.char.noFP[n.id]) then
      if D.Dist(p, n) <= radius and not F.Gone(n) and not idle(n) then out[#out + 1] = n end
    end
  end
  return out
end

-- ------------------------------------------------------------------ in game
local flyingTo
function F:FlyingTo() return flyingTo end
-- the flight you're on: where to, and about how long is left (nil when it isn't known)
function F:InFlight()
  if not flyingTo then return nil end
  local left
  if F.takeoff and F.takeoff.to == flyingTo and F.takeoff.from then
    local secs = F:FlyTime(F.takeoff.from, flyingTo)
    if secs then left = math.max(0, secs - (GetTime() - F.takeoff.t)) end
  end
  return flyingTo, left
end

-- Timing your flights: from the flight master you take off at to the one you land at, measured once
-- per route and kept in QuesticusCollect.ftime["from>to"] = { s = seconds, at = when } (sent with your
-- recordings for the shared database; off with "Help fill the database", like the rest). The route
-- uses it straight away instead of the table's time.
local takeoff
local function nearestNode(here, within)
  local n, d
  for _, x in ipairs(load()) do
    if x.i == here.i then local dd = D.Dist(here, x); if not d or dd < d then n, d = x, dd end end
  end
  if n and d <= within then return n end
end
local function noteTakeoff(dest)
  if not dest then return end
  local here = D:PlayerPos()
  local from = here and nearestNode(here, 80)
  if from and from.id ~= dest.id then takeoff = { from = from, to = dest, t = GetTime() } end
  F.takeoff = takeoff
end
local function noteLanding()
  local f = takeoff
  takeoff = nil
  F.takeoff = nil
  if not f or not QuesticusCollect or (Q.db and Q.db.collect == false) then return end
  local here = D:PlayerPos()
  local at = here and nearestNode(here, 150)
  if not at or at.id ~= f.to.id then return end             -- (landed somewhere else / got off early)
  local secs = math.floor(GetTime() - f.t + 0.5)
  if secs < 5 or secs > 1800 then return end
  QuesticusCollect.ftime = type(QuesticusCollect.ftime) == "table" and QuesticusCollect.ftime or {}
  local key = f.from.id .. ">" .. f.to.id
  if QuesticusCollect.ftime[key] then return end            -- (each route is timed once)
  QuesticusCollect.ftime[key] = { s = secs, at = time and time() or nil }
  load()
  paths[f.from.id] = paths[f.from.id] or {}
  paths[f.from.id][f.to.id] = secs
  F.cache = {}
  F.version = F.version + 1
  Q:Print(L("flight %s -> %s took %d:%02d (recorded for the route)", f.from.name, f.to.name, math.floor(secs / 60), secs % 60))
end
F.NoteLanding = noteLanding

Q:On("TAXIMAP_OPENED", function()
  F:ReadTaxiMap()
  -- you're talking to this flight master, so you know it (even if the map didn't name it)
  local here = D:PlayerPos()
  if here then
    local n, d
    for _, x in ipairs(load()) do
      if x.i == here.i then local dd = D.Dist(here, x); if not d or dd < d then n, d = x, dd end end
    end
    if n and d < 60 and not F:Known(n.id) then F:SetKnown(n.id) end
  end
  if Q.Planner then Q.Planner:Replan(0.2) end
  -- auto fly: the current step is a flight from here
  local s = Q.Planner and Q.Planner.steps and Q.Planner.steps[1]
  if s and s.type == "fly" and s.to and Q.prefs.autoFly == true and not (IsShiftKeyDown and IsShiftKeyDown()) then
    local n = byId[s.to.id]
    if n and n.slot and TakeTaxiNode then
      Q.After(0.3, function()
        flyingTo = n
        noteTakeoff(n)
        pcall(TakeTaxiNode, n.slot)
        Q:Print(L["flying to "] .. n.name)
      end)
    end
  end
end)
-- flights you start yourself: remember where to
if hooksecurefunc and TakeTaxiNode then
  hooksecurefunc("TakeTaxiNode", function(slot)
    for _, n in ipairs(load()) do if n.slot == slot then flyingTo = n end end
    if not takeoff or takeoff.to ~= flyingTo then noteTakeoff(flyingTo) end
    -- the flight step is done: plan from where it lands
    if Q.Planner then Q.Planner.taxiPlanned = nil; Q.Planner:Replan(1.2) end
  end)
end
local function landed()
  if flyingTo then pcall(noteLanding) end
  flyingTo = nil
  local P = Q.Planner
  if P then P.taxiPlanned, P.afterTaxi, P.wasTaxi = nil, nil, nil; P:Replan(0.5) end
  if Q.Pins then Q.After(0.3, function() Q.Pins:RefreshMinimap(true); Q.Pins:RefreshWorld(true) end) end
end
Q:On("PLAYER_CONTROL_GAINED", function()
  if flyingTo and not (UnitOnTaxi and UnitOnTaxi("player")) then landed() end
end)
-- landing, watched directly: PLAYER_CONTROL_GAINED can come while the game still says you're on the
-- flight, and then nothing replanned (the "fly" step stayed after you'd landed)
do
  local wasOn, acc = false, 0
  local w = CreateFrame("Frame")
  w:SetScript("OnUpdate", function(_, el)
    acc = acc + el
    if acc < 0.5 then return end
    acc = 0
    local on = Q.OnTaxi()
    if wasOn and not on then landed() end
    wasOn = on
    -- and whatever else happened (a loading screen on the way, a missed event): standing at the far end
    -- of the "Fly to" step on the ground means it's done
    local P = Q.Planner
    local s = not on and P and P.steps and P.steps[1]
    if s and s.type == "fly" and s.to and GetTime() - (F.flyCheck or 0) > 8 then
      local here = D:PlayerPos()
      if here and here.i == s.to.i and D.Dist(here, s.to) < 200 then
        F.flyCheck = GetTime()
        landed()
      end
    end
  end)
end
-- "New flight path discovered!"
Q:On("UI_INFO_MESSAGE", function(_, msg)
  if type(msg) == "string" and not Q.Secret(msg) and (msg:lower():find("flight path")
    or (type(ERR_NEWTAXIPATH) == "string" and msg == ERR_NEWTAXIPATH)) then
    local here = D:PlayerPos()
    local n, d = nil, nil
    for _, x in ipairs(load()) do
      if here and x.i == here.i then
        local dd = D.Dist(here, x)
        if not d or dd < d then n, d = x, dd end
      end
    end
    if n and d < 80 then F:SetKnown(n.id); if Q.Planner then Q.Planner:Replan(0.5) end end
  end
end)

-- standing at a "get the flight path" spot for a while without learning one: nobody is there
local waited, looked = {}, {}           -- node -> seconds beside him / of those, when it could be told
local watch = CreateFrame("Frame")
local acc2 = 0
watch:SetScript("OnUpdate", function(_, el)
  acc2 = acc2 + el
  if acc2 < 2 then return end
  local dt = acc2
  acc2 = 0
  local s = Q.Planner and Q.Planner.steps and Q.Planner.steps[1]
  if not (s and s.type == "fp" and s.node) or F:Known(s.node.id) then return end
  local here = D:PlayerPos()
  local at = F.MasterPoint(s.node)
  if not (here and here.i == at.i and D.Dist(here, at) <= 25) then return end
  -- (it is certain that he's there: he's only above or below you - Orgrimmar's is on top of the tower)
  -- three minutes beside him and still not there: skipped for this session, never for good
  -- (in a fight, away, or on another floor than his: that says nothing - no mark, only skipped after a while)
  local sg = sightings()
  local can = true
  if sg and sg.CanTell and not F.Confirmed(s.node) then
    local ok, c = pcall(sg.CanTell, here, at)
    can = not ok or c == true
  end
  waited[s.node.id] = (waited[s.node.id] or 0) + dt
  if can then looked[s.node.id] = (looked[s.node.id] or 0) + dt end
  if F.Confirmed(s.node) then
    if waited[s.node.id] >= 180 then
      waited[s.node.id] = 0
      Q.Planner.later["fp" .. s.node.id] = true
      Q.Planner:Replan(0.2)
    end
    return
  end
  local sure = (looked[s.node.id] or 0) >= 30
  if sure or waited[s.node.id] >= 180 then
    -- (this character found nobody: skipped for this session and marked - left out only once several have)
    waited[s.node.id], looked[s.node.id] = 0, 0
    if sg and sure then pcall(sg.Miss, "f" .. s.node.id, at) end
    Q.Planner.later["fp" .. s.node.id] = true
    Q:Print(L["no flight master at "] .. s.node.name .. (F.Gone(s.node) and L[" - left out of routes from now on"] or L[" - skipped for now"]))
    if Q.Planner then Q.Planner:Replan(0.2) end
  end
end)

-- up to repo update #315 those were left out too, for good: they come back once (with any you left out yourself: nothing
-- says which is which)
Q:On("QC_READY", function()
  if not Q.char then return end
  local off, seen = Q.char.noFP, QuesticusCollect and QuesticusCollect.nofp
  for id in pairs(known()) do F.Learned(id) end
  local all = Q.char.noFPv ~= 1
  Q.char.noFPv = 1
  -- (a mark of its own goes as soon as it is certain that he's there; yours stay)
  for id, why in pairs(off or {}) do
    local n = F:Node(id)
    -- (an automatic one was one character's word: it goes - EverArrow's marks of several decide now)
    if n and (why == "auto" or all and F.Confirmed(n)) then off[id] = nil end
  end
  for id in pairs(type(seen) == "table" and seen or {}) do
    local n = F:Node(id)
    if n and F.Confirmed(n) then seen[id] = nil end
  end
end)

-- where the flight master himself stands (the flight node is where the bird lands, often a little way
-- off): the nearest flight master within 120 yards of the node, else the node
function F.MasterPoint(n)
  if not n then return nil end
  if n.fm == nil then
    n.fm = false
    local best, bd
    for _, id in ipairs(D.flightMasters or {}) do
      for _, p in ipairs(D:Points("c" .. id) or {}) do
        if p.i == n.i then
          local d = D.Dist(p, n)
          if d <= 120 and (not bd or d < bd) then best, bd = p, d end
        end
      end
    end
    if best then n.fm = { i = best.i, x = best.x, y = best.y } end
  end
  return n.fm or n
end

Q:Command("flights", "flight masters this character knows", function()
  local t = {}
  for id in pairs(known()) do local n = byId[id] or F:Node(id); t[#t + 1] = n and n.name or tostring(id) end
  table.sort(t)
  Q:Print(#t == 0 and "no flight paths known yet - open a flight master's map once" or (#t .. " known: " .. table.concat(t, ", ")))
end)

-- ------------------------------------------------------------------ hearthstone
-- The route can hearth when that gets you to the next step faster (Planner.lua adds a "hearth" step).
-- Where it takes you: learned when you set it at an innkeeper (HEARTHSTONE_BOUND) and every time you
-- use it (where you land). Until then a guess: the innkeeper in the place GetBindLocation() names.
local HS_ITEM, HS_SPELL = 6948, 8690
F.HS_ITEM = HS_ITEM
local function bindName() return GetBindLocation and GetBindLocation() or nil end
local function innkeeperIn(name)
  if not name or not (D.db and D.db.npc) then return end
  local here = D:PlayerPos()
  local best, bd
  for id, n in pairs(D.db.npc) do
    if n[2] == "Innkeeper" then
      for _, p in ipairs(D:Points("c" .. id) or {}) do
        local sz = D.SubZoneAt and D:SubZoneAt(p.i, p.x, p.y)
        local z = D.ZoneAt and D:ZoneAt(p.i, p.x, p.y)
        local function nm(a) return a and C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(a) end
        if nm(sz) == name or nm(z) == name then
          local d = here and here.i == p.i and D.Dist(here, p) or 1e6
          if not bd or d < bd then best, bd = { i = p.i, x = p.x, y = p.y, name = name, guess = true }, d end
        end
      end
    end
  end
  return best
end
-- where the hearthstone takes you ({i, x, y, name}) or nil
function F:Hearth()
  local name = bindName()
  local h = Q.char and Q.char.hearth
  if h and (not name or h.name == name) then return h end
  if not name then return nil end
  F.hsGuess = F.hsGuess or {}
  if F.hsGuess[name] == nil then F.hsGuess[name] = innkeeperIn(name) or false end
  return F.hsGuess[name] or nil
end
-- seconds until it's ready (0 = now); nil if you don't have one, or the game doesn't tell
function F:HearthCooldown()
  local count = C_Item and C_Item.GetItemCount or GetItemCount
  local n = count and count(HS_ITEM)
  if n and not Q.Secret(n) and n == 0 then return nil end
  local cd = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
  if not cd then return 0 end
  local start, dur = cd(HS_ITEM)
  if Q.Secret(start) or Q.Secret(dur) then return nil end
  if not start or start == 0 or not dur then return 0 end
  return math.max(0, start + dur - (GetTime and GetTime() or 0))
end
-- Is it left out of the route? "off" (the switch), "now" ("No hearthstone" on its step, for half an hour - kept over a /reload), nil.
-- One switch and one half hour with EverArrow, whose own ways hearth too: said there, it counts here (user 2026-12-25:
-- "Add option to turn off hearthstone in routing ... then guide them the quickiest way possible without the hearthstone")
F.NOT_NOW = 1800
local function eaHearth()
  local e = rawget(_G, "EverArrow")
  return type(e) == "table" and type(rawget(e, "HearthOff")) == "function" and e or nil
end
local function clockNow() return time and time() or 0 end
function F.HearthOff()
  local t = Q.char and tonumber(Q.char.noHearth)
  if t and t > clockNow() and t <= clockNow() + F.NOT_NOW then return "now" end
  if Q.prefs.hearth == false then return "off" end
  local e = eaHearth()
  if e then local ok, w = pcall(e.HearthOff, e); if ok then return w end end
  return nil
end
local telling
local function tell(name, on)
  local e = eaHearth()
  if not e then return end
  telling = true
  pcall(e[name], e, on)
  telling = nil
end
function F.SetHearth(on)
  Q.prefs.hearth = on and true or false
  if on and Q.char then Q.char.noHearth = nil end
  tell("SetHearth", Q.prefs.hearth)
end
function F.HearthNotNow()
  if Q.char then Q.char.noHearth = clockNow() + F.NOT_NOW end
  tell("HearthNotNow")
end
-- said in EverArrow (its step card, its settings): the route is worked out again
Q:On("QC_READY", function()
  local e = eaHearth()
  if not e or F.hearthHooked or type(rawget(e, "RegisterCallback")) ~= "function" then return end
  F.hearthHooked = true
  pcall(e.RegisterCallback, e, "HEARTH", function(what)
    if what == "on" and Q.char then Q.char.noHearth = nil end
    if telling or not Q.Planner then return end
    Q.After(0, function() Q.Planner:BuildAsync() end)
  end)
end)
-- the time a hearth takes: the cast and the loading screen
F.HEARTH_T = 25
local function setHearth(p)
  if not (p and Q.char) then return end
  Q.char.hearth = { i = p.i, x = p.x, y = p.y, name = bindName(), t = time and time() }
end
Q:On("HEARTHSTONE_BOUND", function()
  Q.After(0.5, function() setHearth(D:PlayerPos()); if Q.Planner then Q.Planner:Replan(1) end end)
end)
local hsCast
Q:On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spell)
  if unit ~= "player" or Q.Secret(spell) or spell ~= HS_SPELL then return end
  hsCast = GetTime and GetTime() or 0
end)
-- landed: that's where it takes you; the hearth step is done, replan from here
Q:On("PLAYER_ENTERING_WORLD", function()
  if not hsCast then return end
  Q.After(1, function()
    if hsCast and (GetTime() - hsCast) < 60 then setHearth(D:PlayerPos()) end
    hsCast = nil
    if Q.Planner then Q.Planner:Replan(0.5) end
  end)
end)
-- (no loading screen for a short hop: a big jump in position just after the cast counts too)
do
  local last
  local f = CreateFrame("Frame")
  local acc = 0
  f:SetScript("OnUpdate", function(_, el)
    acc = acc + (el or 0)
    if acc < 0.5 then return end
    acc = 0
    local p = D:PlayerPos()
    if hsCast and p and last and (p.i ~= last.i or D.Dist(p, last) > 200) and GetTime() - hsCast < 30 then
      setHearth(p)
      hsCast = nil
      if Q.Planner then Q.Planner:Replan(0.5) end
    end
    last = p
  end)
end
