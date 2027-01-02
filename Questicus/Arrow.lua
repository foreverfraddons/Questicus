-- Questicus -> EverArrow: EverArrow (it comes with Questicus and is required) does all the way-finding -
-- the arrow, the heads up, the line on the world map and the minimap, the marker in the world. Questicus
-- hands it the route's target (the step you're on, or your corpse while you're a ghost) through
-- EverArrow's public API (EverArrow:SetTarget, source "Questicus") with the step's own information.
-- Questicus has no arrow, pathing, map pin, line from you or marker of its own (users 2026-12-10, 2026-12-12:
-- "Questicus uses strictly EverArrow for navigation"). It only hands EverArrow targets - the step, your corpse,
-- your /way pins (Way.lua) - and asks EverArrow:Route for the way when it needs one (Guide's "on the way").
local Q = Questicus
local L = Q.L
local D = Q.Data
local A = {}
Q.Arrow = A

local function shortText(s)
  if not s then return "" end
  if s.type == "accept" then return L["Accept: "] .. (s.title or "")
  elseif s.type == "turnin" then return L["Turn in: "] .. (s.title or "")
  elseif s.type == "complete" then
    -- name what the arrow points at: the objective and its quest ("Young Paletusk - Drive Them Back")
    local t = Q.Guide.targetOf
    if t and t.id then
      local info = Q.Quests:Info(t.id)
      local m = Q.Planner.Meta(t.id)
      local l = m and m.lines and m.lines[t.li]
      -- (not a trigger "t<id>" or the game's own quest waypoint "q<id>": those have no name of their own - R-4,
      -- EverArrow showed "q8921 - The Ectoplasmic Distiller")
      local k1 = t.key and t.key:sub(1, 1)
      local named = k1 == "c" or k1 == "o" or k1 == "i" or (t.key and t.key:sub(1, 4) == "taxi")
      local what
      -- (an unseen counter: the log's words for it, else the quest alone)
      if l and Q.Planner.Unseen(l.key) then what = Q.Planner.LineName(t.id, m, t.li)
      elseif not (not l and Q.Planner.Unseen(t.key)) then what = (l and l.name) or (named and D:Name(t.key)) or nil end
      local title = (info and info.title) or ""
      local more = (s.titles and #s.titles > 1) and (" +" .. (#s.titles - 1)) or ""
      return (what and (what .. " - ") or "") .. title .. more
    end
    return (s.titles and s.titles[1] or L["Objectives"]) .. ((s.titles and #s.titles > 1) and (" +" .. (#s.titles - 1)) or "")
  elseif s.type == "task" then return ((s.task and (s.task.short or s.task.text) or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
  -- every other step (buy, hearth, boat / zeppelin / tram, fly, flight path, explore, before the dungeon): the
  -- guide's own short line without colours (R-4: EverArrow got these with no title at all)
  if s.type == "buy" then
    local item = s.item and ((Q.GetItemInfo and Q.GetItemInfo(s.item)) or D:Name("i" .. s.item)) or "?"
    if not s.npc or s.npc == "?" then return L("Buy %s", item) end
    return L("Buy %s from %s", item, s.npc)
  end
  local ok, txt = pcall(Q.Guide.StepText, s, true)
  if ok and type(txt) == "string" and txt ~= s.type then
    txt = txt:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", "")
      :gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|n", " "):gsub("\n", " ")
    return txt
  end
  return ""
end
A.ShortText = shortText

-- while a ghost: where your corpse is (the game's corpse marker, else where you died)
local function corpse()
  if not (UnitIsGhost and UnitIsGhost("player")) then return end
  if C_DeathInfo and C_DeathInfo.GetCorpseMapPosition and C_Map and C_Map.GetBestMapForUnit then
    local map = C_Map.GetBestMapForUnit("player")
    for _ = 1, 4 do
      if not map then break end
      local ok, pos = pcall(C_DeathInfo.GetCorpseMapPosition, map)
      if ok and pos then
        local mx, my
        if pos.GetXY then mx, my = pos:GetXY() else mx, my = pos.x, pos.y end
        if mx and (mx > 0 or my > 0) then
          local i, x, y = D:WorldPos(map, mx, my)
          if i then return { i = i, x = x, y = y } end
        end
      end
      local info = C_Map.GetMapInfo and C_Map.GetMapInfo(map)
      map = info and info.parentMapID
      if map == 0 then map = nil end
    end
  end
  return Q.Planner and Q.Planner.deathPos
end
A.Corpse = corpse

-- EverArrow itself (nil only if it failed to load - Questicus.toc requires it)
function A.EverArrow()
  local e = rawget(_G, "EverArrow")
  if type(e) ~= "table" or type(rawget(e, "SetTarget")) ~= "function" or type(rawget(e, "ClearTarget")) ~= "function" then return nil end
  return e
end
A.ceded = true                  -- (EverArrow reads this: Questicus never shows an arrow / heads up of its own)

-- the way from a to b as EverArrow walks it (its public API): { a's next corner, ..., b } on one continent,
-- else nil. Only for reading (Guide's "on the way"); nothing is drawn by Questicus.
function A.Route(a, b)
  local ea = A.EverArrow()
  local fn = ea and rawget(ea, "Route")
  if type(fn) ~= "function" or not (a and b) or a.i ~= b.i then return nil end
  local ok, path = pcall(fn, ea, { i = a.i, wx = a.x, wy = a.y }, { i = b.i, wx = b.x, wy = b.y })
  if ok and type(path) == "table" and #path > 0 then return path end
  return nil
end

local handed                    -- what Questicus last gave EverArrow
local function plain(t) return type(t) == "string" and (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) or t end
-- ------------------------------------------------------------------ sitting by the campfire
-- The Great Outdoors (the camping tutorial before Camping 101): /sit by the campfire, a minute of Welcoming Campfire
-- (spell 1229739) counts down, then Boosted Rest (1229451) completes it. While the step is one of those quests, the
-- arrow's step says to sit and, once sitting, how long is left (user 2026-12-19: "after sitting a countdown should
-- start with the ever arrow step showing wait till you get the buff with the countdown on it")
-- (the campfire is two objects: 460003, and 529161, which ForeverDB names since 2026.12.31)
A.CAMP_WAIT, A.CAMP_REST, A.CAMP_FIRE = 1229739, 1229451, { [460003] = true, [529161] = true }
local function aura(id)
  local f = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
  if not f then return nil end
  local ok, a = pcall(f, id)
  if not ok or type(a) ~= "table" then return nil end
  return a
end
local campSeen                  -- (GetTime when Welcoming Campfire was last on you)
-- the camp quests of a step: those that ask for the campfire object and aren't done yet (and its log entry)
local function campQuest(s)
  if not (s and s.type == "complete") then return nil end
  for _, id in ipairs(s.quests or {}) do
    local x = D:QuestExtra(id)
    for _, o in ipairs(x and x[9] or {}) do
      if A.CAMP_FIRE[o] then
        local e = Q.Quests.log[id]
        if not (e and e.complete) then return id, e end
      end
    end
  end
end
-- nil, or { text, left } for the step: "Type /sit ..." or "Keep sitting - Boosted Rest in 0:42"
function A.CampWait(s)
  local id, e = campQuest(s)
  if not id then return nil end
  if aura(A.CAMP_REST) then return nil end
  local now = GetTime and GetTime() or 0
  local w = aura(A.CAMP_WAIT)
  if w then
    campSeen = now
    -- (the time read inside pcall: a restricted aura table must not error five times a second)
    local ok, exp = pcall(function() return w.expirationTime end)
    if ok and exp ~= nil and not Q.Secret(exp) and type(exp) == "number" and exp > 0 and GetTime then
      local left = math.max(0, math.floor(exp - now + 0.5))
      return { text = L("Keep sitting - Boosted Rest in %s", ("%d:%02d"):format(math.floor(left / 60), left % 60)), left = left }
    end
    return { text = L["Keep sitting - Boosted Rest comes in a minute"] }
  end
  -- (the countdown just ended and Boosted Rest isn't here yet: any moment now)
  if campSeen and now - campSeen < 5 then return { text = L("Keep sitting - Boosted Rest in %s", "0:00"), left = 0 } end
  -- (never saw the countdown this session, but the quest's own "sit" objective is done - the aura may be hidden from
  -- addons. Once it was seen and is gone, you stood up: sit again)
  if not campSeen and e and type(e.objectives) == "table" and #e.objectives > 1 then
    local o = e.objectives[1]
    local ok, fin = pcall(function() return o.finished end)
    if ok and fin == true then return { text = L["Keep sitting - Boosted Rest comes in a minute"] } end
  end
  return { text = L["Type /sit next to the campfire and stay seated for a minute"] }
end

-- how to get there, and what to do there (user 2026-12-26, "Accept The Mindless Ones" with its kills under it: "the how should say Follow the arrow
-- to Shadow Priest Sarvis and the objective underneath should be Accept the Quest"; then The Damned +1 with what Novice Elreth requires: "How should
-- be Follow the arrow to quest location then under it say KIll duskbats and scavengers till you collect all items ... check to make sure all other
-- quests receive the correct formatting"). EverArrow gets them on their own (data.how, data.todo) and, for an older one, as the first objectives.
-- (tip: a portal or a dungeon's door on the way says how instead)
local function guidance(s, tip)
  if s.run then return nil end
  local GD, to, todo = Q.Guide, nil, nil
  if s.type == "accept" or s.type == "turnin" then
    if s.npc and s.npc ~= "?" and not s.startItem then to = s.npc end
    todo = { s.type == "accept" and L["Accept the quest"] or L["Hand in the quest"] }
  elseif s.type == "complete" and GD.TodoLines then
    todo = GD.TodoLines(s)
    local camp = A.CampWait(s)
    if camp then todo = { camp.text } end
    -- (nobody knows where: nothing to follow, unless the game does)
    to = s.dungeon or (not s.unknown or D:QuestWaypoint((s.quests or {})[1])) and true or nil
  else return nil end
  local how = not tip and to and L["How: "] .. (to == true and L["Follow the arrow to the quest location"] or L("Follow the arrow to %s", to)) or tip or nil
  return how, todo
end
-- the step, for EverArrow to show: what to do, its quests, their objectives, why it's on the route
local function stepData(s, title)
  local GD = Q.Guide
  local data = { from = "Questicus", step = GD and GD.focus, title = title }
  if not s then return data end
  data.type = s.type
  -- (for the icon on the minimap and in the world; and: Questicus has an icon of its own on the maps, the game's pin isn't needed there)
  data.what = GD.WhatKind and GD.WhatKind(s) or nil
  data.pinned = true
  data.text = GD.StepText and plain(GD.StepText(s)) or title
  data.quests = s.quests
  data.titles = s.titles or (s.title and { s.title }) or nil
  data.npc = s.npc ~= "?" and s.npc or nil
  local lines = {}
  local port, inside = GD.PortTip and GD.PortTip(s, GD.focus), GD.InsideTip and GD.InsideTip(s)
  local how, todo = guidance(s, port or inside)
  if s.type ~= "accept" and s.type ~= "turnin" or s.run then
    for _, l in ipairs(GD.ObjectiveLines and GD.ObjectiveLines(s, todo ~= nil) or {}) do lines[#lines + 1] = plain(l) end
  end
  for k, l in ipairs(todo or {}) do todo[k] = plain(l); table.insert(lines, k, todo[k]) end
  if how and how ~= port and how ~= inside then table.insert(lines, 1, how) end
  if port then table.insert(lines, 1, port) end
  if inside then table.insert(lines, 1, inside) end
  data.how, data.todo = how, todo
  data.objectives = lines
  local why = {}
  for _, w in ipairs(s.why or {}) do why[#why + 1] = plain(w) end
  data.why = why
  data.level = s.qlevel
  -- (the campfire: what to do now - the heads up's step line)
  local camp = A.CampWait(s)
  if camp then data.text = camp.text end
  return data
end
-- who / what the arrow points at: "c<npc id>" / "o<object id>" (the same keys EverArrow uses)
local function targetKey(p, s)
  local k = p and p.key
  if not k and s and s.type == "complete" then k = Q.Guide.targetOf and Q.Guide.targetOf.key end
  if not k and s and s.point then k = s.point.key end
  if type(k) == "string" and (k:sub(1, 1) == "c" or k:sub(1, 1) == "o") then return k end
end
local function stepKey(s) return s and ((s.type or "") .. ":" .. table.concat(s.quests or {}, ",")) or "" end
-- (which step exactly: travel steps have no quests, a quest done in parts has a step per part)
local function stepId(s)
  if not s then return "" end
  local parts = {}
  for q, t in pairs(s.partText or {}) do parts[#parts + 1] = tostring(q) .. "=" .. tostring(t) end
  table.sort(parts)
  return table.concat({ stepKey(s), tostring(s.to and (s.to.id or s.to.name) or ""), tostring(s.toName or ""),
    tostring(s.node and s.node.id or ""), tostring(s.area and s.area.key or ""), tostring(s.item or ""),
    tostring(s.task and s.task.key or ""), table.concat(parts, ";") }, "|")
end
-- the objectives' counts: a change re-sends the step (same spot and title - EverArrow keeps leading)
local function objSig(s)
  -- (the portal tip goes when you're there, or get the flight path)
  local port = s and Q.Guide.PortTip and Q.Guide.PortTip(s, Q.Guide.focus) or ""
  port = port .. (s and Q.Guide.InsideTip and Q.Guide.InsideTip(s) or "")
  if not (s and s.type == "complete" and Q.Guide.ObjectiveLines) then return port end
  local ok, lines = pcall(Q.Guide.ObjectiveLines, s)
  local camp = A.CampWait(s)
  return port .. (ok and type(lines) == "table" and table.concat(lines, "|") or "") .. (camp and ("|" .. camp.text) or "")
end
-- (R-4, the EverArrow chat: "ever arrow keeps turning off ... while following the leader". A moment with no target -
-- no position, a rebuild, a step with no spot - keeps the last one handed; only A.NIL_GRACE seconds of nothing clear
-- it. A deliberate stop - pause, collection mode, a hand-off - clears at once: EverArrow skips its own 2 s wait.)
A.NIL_GRACE = 10
local nilSince
local function clearNow(ea)
  nilSince = nil
  if handed then pcall(ea.ClearTarget, ea, "Questicus", true); handed = nil end
end
-- the height of a dungeon's door, from EverArrow's list: one of Dire Maul's lies in a tunnel 40 yards under the grass
local function doorZ(ea, p)
  if p.z then return p.z end
  local DG = Q.Dungeons
  if not (p.dungeon and type(ea.Doors) == "function" and DG and DG.InstanceOf) then return nil end
  local ok, l = pcall(function() local inst = DG.InstanceOf(p.dungeon); return inst and ea.Doors(inst) end)
  local z, bd
  for _, d in ipairs(ok and type(l) == "table" and l or {}) do
    if d.i == p.i and d.z and d.x and d.y then
      local far = (d.x - p.x) ^ 2 + (d.y - p.y) ^ 2
      if far < 40 * 40 and (not bd or far < bd) then z, bd = d.z, far end
    end
  end
  return z
end
-- Who leads when EyeKneed shows you somewhere, too (user 2026-12-30: "Questicus keeps taking over while I have a route set by eyekneed when I get
-- close to objectives for the route"): both asked with 60, and with two alike EverArrow follows the newest. The nearest spot of a step changes as you
-- come close, which is a new target each time. So the route asks a little below EyeKneed - and above it only for what you pick in Questicus while
-- EyeKneed leads: that step, or that quest, until it is done or you ask EyeKneed for something new.
A.ROUTE, A.PICKED = 58, 61
-- what EyeKneed leads you to: its farm route (all its stops are one), else the one place; nil: nothing
local function eyes(ea)
  local fn = rawget(ea, "TargetOf")
  if type(fn) ~= "function" then return nil end
  local ok, t = pcall(fn, ea, "EyeKneed")
  if not (ok and type(t) == "table") or t.done then return nil end
  local E = rawget(_G, "EyeKneed")
  if type(E) ~= "table" then return t.title or true end
  local R, TK = rawget(E, "Run"), rawget(E, "Track")
  local aim, route
  if type(TK) == "table" and type(rawget(TK, "Current")) == "function" then
    local ok2, a = pcall(TK.Current, TK)
    aim = ok2 and a or nil
  end
  if type(R) == "table" and type(rawget(R, "Route")) == "function" then
    local ok2, r = pcall(R.Route)
    route = ok2 and r or nil
  end
  -- (a vendor on the side, asked for during a route, isn't the route)
  if route and (type(aim) ~= "table" or aim.stay or type(route) == "table" and route.id ~= nil and aim.key == "route:" .. tostring(route.id)) then return route end
  return aim or t.title or true
end
-- is EyeKneed's what the arrow follows now? (what Questicus would start by itself waits then)
function A.EyeLeads()
  local ea = A.EverArrow()
  local fn = ea and rawget(ea, "GetTarget")
  if type(fn) ~= "function" then return false end
  local ok, t = pcall(fn, ea)
  return ok and type(t) == "table" and t.source == "EyeKneed"
end
-- what the route is all about: a grind spot, a farm, a dungeon, an event, a secret
local function mode() local c = Q.char; return table.concat({ tostring(c.gmode), tostring(c.farm), tostring(c.dmode), tostring(c.emode), tostring(c.xmode) }, "|") end
local mine                      -- { eye = what EyeKneed led to then, focus = quest id | quests = { ids } | step = stepId | mode = what mode() says }
-- you picked something in Questicus: a quest in focus, quests to do next, or (neither) the step the arrow is put on
function A.Picked(focus, quests)
  local ea = A.EverArrow()
  local eye = ea and eyes(ea)
  mine = nil
  if not eye then return end
  mine = { eye = eye, focus = focus, quests = quests, t = GetTime and GetTime() or 0 }
  if not (focus or quests) then
    -- (what is handed over: a dungeon run's hand-in comes before the run itself)
    local _, s = Q.Guide:Target()
    if s then mine.step = stepId(s) else mine = nil end
  end
end
-- a grind spot, a farm, a dungeon, an event or a secret, started by you (called when it is set): as long as it is on
function A.PickedMode()
  local ea = A.EverArrow()
  local eye = ea and eyes(ea)
  mine = eye and { eye = eye, mode = mode() } or nil
end
local function priority(ea, s)
  local eye = eyes(ea)
  if mine then
    local on = eye == mine.eye
    if on and mine.mode then on = mode() == mine.mode
    elseif on and mine.focus then on = Q.char.focus == mine.focus
    elseif on and mine.quests then
      local has = false
      for _, id in ipairs(s.quests or {}) do for _, q in ipairs(mine.quests) do if id == q then has = true end end end
      -- (the route is worked out again first)
      if has then mine.seen = true else on = not mine.seen and (GetTime and GetTime() or 0) - mine.t < 10 end
    elseif on then on = stepId(s) == mine.step end
    if not on then mine = nil end
  end
  return mine and A.PICKED or A.ROUTE, eye
end
-- The trips you start in Questicus (to a trainer, a bank, a vendor, the auction house, the next stop of the day's plan): above the route, and under
-- EyeKneed as soon as you ask it for something after that (user 2026-12-30, asked whether EyeKneed should win over a /way or a trip of Questicus':
-- "the /way wins but questicus does not"). The trip isn't lost: with EyeKneed done it leads on. A /way of your own keeps its 90 (Way.lua)
A.TRIP, A.TRIP_WAITS = 90, 59
local trips = {}                -- by source: { t = what EverArrow was given, held = EverArrow's own table of it }
local over = {}                 -- by source: { eye = what EyeKneed led to when you last pressed for a trip, who = which kind of trip }: all its legs come before that
local function giveTrip(ea, r, pr)
  local src = r.t.source
  local old = type(rawget(ea, "TargetOf")) == "function" and ea:TargetOf(src)
  -- (reached or stopped: finished for EverArrow; with another say: it would keep the first one for the same place)
  if type(old) == "table" and (old.done or old.priority ~= pr) then pcall(ea.ClearTarget, ea, src, true) end
  r.t.priority = pr
  local ok, done, why = pcall(ea.SetTarget, ea, r.t)
  r.held = ok and done and type(rawget(ea, "TargetOf")) == "function" and ea:TargetOf(src) or nil
  return ok, done, why
end
local function say(source, eye, who)
  local o = over[source]
  return (eye == nil or o and eye == o.eye and who == o.who) and A.TRIP or A.TRIP_WAITS
end
-- (a /way you typed wins: what goes on by itself meanwhile stays just under it, and leads when that one is reached)
local UNDER = A.TRIP - 1
local function typed(ea, source)
  local W = Q.Way
  if not (W and W.SOURCE) or source == W.SOURCE or trips[W.SOURCE] or type(rawget(ea, "TargetOf")) ~= "function" then return false end
  local t = ea:TargetOf(W.SOURCE)
  return type(t) == "table" and not t.done
end
local function rank(source, eye, r) local pr = say(source, eye, r.who); return r.under and pr == A.TRIP and UNDER or pr end
-- does EyeKneed lead, and come before the trips of that source? (what goes on by itself then waits)
function A.EyeFirst(source)
  local ea = A.EverArrow()
  return A.EyeLeads() and say(source, eyes(ea)) == A.TRIP_WAITS
end
-- t: as for EverArrow:SetTarget; auto: it goes on by itself (the next stop), you didn't press for it just now; who: whose legs these are, when several kinds share a source
-- -> ok, done, why
function A.Trip(ea, t, auto, who)
  local eye = eyes(ea)
  local r = { t = t, who = who, under = auto and typed(ea, t.source) or nil }
  if not auto then over[t.source] = eye and { eye = eye, who = who } or nil end
  t.auto = auto and true or nil
  trips[t.source] = nil
  local ok, done, why = giveTrip(ea, r, rank(t.source, eye, r))
  if ok and done and r.held then trips[t.source] = r end
  return ok, done, why
end
-- (the source has something else to lead to now: a /way you typed)
function A.NoTrip(source) trips[source] = nil end
local function checkTrips(ea)
  if next(trips) == nil and next(over) == nil then return end
  local eye = eyes(ea)
  -- (nothing to step back for: they lead, whatever their say)
  if not eye then for src in pairs(over) do over[src] = nil end end
  local l
  for src, r in pairs(trips) do
    local now = ea:TargetOf(src)
    if now ~= r.held then trips[src] = nil
    elseif eye and not now.done and now.priority ~= rank(src, eye, r) then l = l or {}; l[#l + 1] = r end
  end
  if not l then return end
  -- (two of them: the one you asked for last stays the last)
  table.sort(l, function(a, b) return (tonumber(a.held.seq) or 0) < (tonumber(b.held.seq) or 0) end)
  -- (not a new wish of yours)
  for _, r in ipairs(l) do r.t.auto = true; giveTrip(ea, r, rank(r.t.source, eye, r)) end
end
local function handTo(ea, p, s, title, isCorpse)
  if not p then
    if not handed then nilSince = nil; return end
    -- (back alive with no step to go to: the corpse target goes at once)
    if handed.corpse then clearNow(ea); return end
    -- (the route moved on to a step with no spot: the old target goes - EverArrow's own 2 s wait smooths it)
    if s and stepId(s) ~= handed.id then
      nilSince = nil
      pcall(ea.ClearTarget, ea, "Questicus"); handed = nil
      return
    end
    -- (the route is really over: built from where you are, nothing left - at once)
    local P = Q.Planner
    if not s and P.steps and P.steps ~= P.PAUSED and #P.steps == 0 and not P.co and D:PlayerPos() then
      clearNow(ea); return
    end
    local t = GetTime and GetTime()
    if not t then clearNow(ea); return end
    nilSince = nilSince or t
    if t - nilSince >= A.NIL_GRACE then clearNow(ea) end
    return
  end
  nilSince = nil
  local key = targetKey(p, s)
  local sk, os = stepKey(s), objSig(s)
  local pr, eye = 95, nil
  if s then pr, eye = priority(ea, s) end
  if handed and handed.i == p.i and math.abs(handed.x - p.x) < 3 and math.abs(handed.y - p.y) < 3 and handed.t == title
    and handed.k == key and handed.s == sk and handed.o == os then
    if handed.pr == pr then return end
    -- (only while it matters, and not one you stopped)
    local tg = eye and type(rawget(ea, "TargetOf")) == "function" and ea:TargetOf("Questicus")
    if not eye or type(tg) == "table" and tg.done then return end
  end
  -- (another say: EverArrow keeps the first one's for a spot a few yards from the last, until that is taken back)
  if handed and handed.pr ~= pr and eye then pcall(ea.ClearTarget, ea, "Questicus", true) end
  handed = { i = p.i, x = p.x, y = p.y, t = title, k = key, s = sk, o = os, pr = pr, id = stepId(s), corpse = isCorpse or nil }
  local npcName = s and (s.type == "accept" or s.type == "turnin" or s.type == "buy") and s.npc ~= "?" and s.npc or nil
  if not npcName and key and key:sub(1, 1) == "c" and not Q.Planner.Unseen(key) then npcName = D:Name(key) end
  local ok, done = pcall(ea.SetTarget, ea, { source = "Questicus", i = p.i, wx = p.x, wy = p.y, wz = doorZ(ea, p), title = title,
    key = key, npcName = npcName, icon = s and Q.Guide.StepIcon and Q.Guide.StepIcon(s) or nil,
    data = stepData(s, title), priority = pr, stay = true, quiet = true })
  if not (ok and done) then handed = nil return end
  -- (for the same place it only takes what is new about it, not the say: what it really holds)
  if s and type(rawget(ea, "TargetOf")) == "function" then local tg = ea:TargetOf("Questicus"); handed.pr = type(tg) == "table" and tonumber(tg.priority) or pr end
end
function A.HandOff()
  if handed then
    local ea = A.EverArrow()
    if ea then pcall(ea.ClearTarget, ea, "Questicus", true) end
    handed = nil
  end
  nilSince = nil
end

-- Pause and Stop: EverArrow drops what it leads to and waits for you to pick something (user 2026-12-26: "if a user presses pause or stop in
-- questicus, ever arrow should clear its task and wait for instruction from the user"; T-0039). Stop counts while its menu is up; the menu a
-- level 60 character starts with, nothing pressed, isn't one.
local waits, pressed
function A.Pressed(stop)
  if not stop then pressed = true return end
  -- (looked at a moment later: grind mode also stops on the way to something else, and that isn't a Stop)
  Q.After(0, function() if Q.char and Q.Planner.Idle() then pressed, Q.char.halted = true, true; A:Update() end end)
end
local function tellWait(ea)
  if type(rawget(ea, "Wait")) ~= "function" then return end
  local P = Q.Planner
  if Q.char.halted and not P.Idle() then Q.char.halted = nil end
  local on = not (Q.CollectOnly and Q.CollectOnly()) and (P.Paused() or Q.char.halted == true)
  local now = pressed
  pressed = nil
  if on == waits and not (on and now) then return end
  waits = on
  if on and now then handed, nilSince = nil, nil end       -- (EverArrow clears ours too; your corpse is handed again below)
  pcall(ea.Wait, ea, on, on and not now or nil)
end
-- a quest you picked while the route is paused: EverArrow leads there (nil: no longer). true = it does
function A.LeadQuest(id)
  local ea = A.EverArrow()
  if not ea or type(rawget(ea, "LeadQuest")) ~= "function" then return false end
  tellWait(ea)
  local ok, done = pcall(ea.LeadQuest, ea, id)
  return ok and done == true
end
-- hand EverArrow what Questicus' route points at now
function A:Update()
  if not (Q.char and Q.char.surveyDone) then return end
  local ea = A.EverArrow()
  if not ea then return end
  tellWait(ea)
  checkTrips(ea)
  local p, s = Q.Guide:Target()
  local body = corpse()
  if body then p, s = body, nil end
  local off = Q.CollectOnly and Q.CollectOnly()
  -- (paused / collection mode: Questicus leads nowhere on purpose - the arrow goes at once)
  if off or (not body and Q.Planner.Idle and Q.Planner.Idle()) then clearNow(ea); return end
  handTo(ea, p, (not body) and s or nil, body and L["Your corpse"] or shortText(s), body ~= nil)
end
A.Refresh = A.Update
function A:Preview() end        -- (layout mode: EverArrow's own windows are moved in EverArrow's layout mode)

-- the target moves as you go (the nearest open spot of a kill / collect step): checked a few times a second
local ticker = Q.Worker()
local acc = 0
ticker:SetScript("OnUpdate", function(_, el)
  acc = acc + el
  if acc < 0.2 then return end
  acc = 0
  A:Update()
end)
Q:On("QC_TARGET_CHANGED", function() A:Update() end)
Q:On("QC_PLAN_UPDATED", function() A:Update() end)

-- EverArrow's settings (the arrow, the heads up, the marker in the world, its layout mode)
function A.Settings()
  if SlashCmdList and SlashCmdList.EVERARROW then SlashCmdList.EVERARROW("") return true end
  Q:Print(L["EverArrow isn't loaded - Questicus needs it for the arrow (it comes with Questicus)."])
end
function Q:ToggleArrow() A.Settings() end
Q:Command("arrow", "EverArrow's settings (the arrow, heads up and the marker in the world)", function() A.Settings() end)

Q:On("QC_READY", function()
  if not A.EverArrow() then
    Q:Print(L["EverArrow isn't loaded - Questicus needs it for the arrow (it comes with Questicus)."])
  end
end)
