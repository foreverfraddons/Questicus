-- Questicus' run guide: step by step through a dungeon (user 2026-12-22: "Questicus needs to work together with everarrow
-- inside dungeons to guide you through the dungeon its self, show step through the dungeon, guiding you to doing quests, what
-- to do step by step ... rather then just saying do the dungeon").
-- Outside, a dungeon is one step of the route. Once you're in it, the route is the run itself: the next boss, the door,
-- gong or lever that opens the way, the quest objectives, pick-ups and hand-ins inside, then the way out. EverArrow leads
-- to each of them: it knows the dungeon's walking map, says the way in words and shows it on its dungeon map (the game
-- gives no position inside, so it goes by the door, bosses, people you talk to, loot and rooms).
-- The order: the bosses as RunData.lua has them (a door that opens later isn't on the walking map), the rest put in where
-- it costs the least walking. What's done is dropped: bosses killed in this run (Runs.lua, EverArrow), your quest log,
-- "Done" for what the game doesn't tell.
local Q = Questicus
local L = Q.L
local T, D, QS, P = Q.T, Q.Data, Q.Quests, Q.Planner
local RG = Q.RunGuide
local max, min, sqrt, floor = math.max, math.min, math.sqrt, math.floor

local WHITE, DIM, GOLD, GOOD = T.HEX.white, T.HEX.dim, T.HEX.gold, T.HEX.good
local function c(hex, s) return Q.Color(hex, s) end
local SKULL = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"
local HAND = "Interface\\Icons\\INV_Misc_Key_14"
local DOOR = Q.MEDIA .. "i_portal"
local function QMARK() return Q.T.PicText("Interface\\GossipFrame\\ActiveQuestIcon", 12) .. " " end

RG.FEW = 4                 -- an objective with this many spots inside or fewer (or all of them close together) is a stop
RG.CLOSE = 45              -- of its own; one spread over the dungeon is done on the way
RG.SAME = 20               -- yards
RG.retried = {}
RG.ROUND = 1.35            -- a way that isn't measured yet: the straight line times this

local function ea()
  local e = rawget(_G, "EverArrow")
  if type(e) ~= "table" or type(rawget(e, "Dungeon")) ~= "table" then return nil end
  return e
end

-- ------------------------------------------------------------------ where you are
-- the instance map of the party dungeon you're in, or nil
local function whereInst()
  if not GetInstanceInfo then return nil end
  local _, kind, _, _, _, _, _, id = GetInstanceInfo()
  if Q.Secret(kind) or Q.Secret(id) or kind ~= "party" or type(id) ~= "number" then return nil end
  return id
end
-- this run's own notes: { inst, t = last looked at, ev = {}, skip = {}, part, door, at = { x, y, z }, last = boss, left }. They
-- belong to the run in this dungeon until it's reset, "New run" is pressed or two hours pass (not to Runs' own record of it: that
-- one starts anew when the server shows another copy number, which it does in the middle of a run)
local function now() return time and time() or 0 end
local function state()
  local s = Q.char.runNotes
  -- (just out, or the loading screen: the last run's stay as they are)
  if RG.inst == nil then return type(s) == "table" and s.ev and s or { ev = {}, skip = {}, seen = {}, old = {} } end
  if type(s) ~= "table" or s.inst ~= RG.inst or now() - (s.t or 0) > 7200 then
    s = { inst = RG.inst, ev = {}, skip = {}, seen = {}, old = {} }
    Q.char.runNotes = s
  end
  s.t = now()
  return s
end
RG.State = state

-- the run guide leads now: the instance, or nil
function RG.On()
  if not (RG.inst and Q.char and Q.char.surveyDone and Q.prefs and D:Ready()) then return nil end
  if Q.prefs.runGuide == false or P.Paused() or Q.char.gmode or (Q.CollectOnly and Q.CollectOnly()) then return nil end
  local n = Q.char.runNotes
  if type(n) == "table" and n.inst == RG.inst and n.left then return nil end
  return RG.inst
end

-- ------------------------------------------------------------------ spots inside
local spotCache, giverCache = {}, {}
-- where a creature / object stands in this instance: { { x, y }, ... }
local function spots(key)
  local l = spotCache[key]
  if l then return l end
  l = {}
  for _, g in ipairs(D.db.spw and D.db.spw[key] or {}) do
    if g[1] == RG.inst then for j = 2, #g - 1, 2 do l[#l + 1] = { x = g[j], y = g[j + 1], key = key } end end
  end
  spotCache[key] = l
  return l
end
RG.Spots = spots
-- the quests someone (or something) in here gives
local function giversHere()
  local l = giverCache[RG.inst]
  if l then return l end
  l = {}
  for id, givers in pairs(D.db.qg or {}) do
    for _, g in ipairs(givers) do
      local key = type(g) == "number" and "c" .. g or g
      if type(key) == "string" and spots(key)[1] then l[#l + 1] = id; break end
    end
  end
  table.sort(l)
  giverCache[RG.inst] = l
  return l
end

-- ------------------------------------------------------------------ how far it is on foot (EverArrow's walking map)
local lens, queue, asked = {}, {}, {}
local worker
-- (worked out at once: the planner's own replans wait up to 5 s between two, and this costs next to nothing)
local function rebuild() if RG.On() then P:Build() end end
local function soon(sec) Q.Throttle("runguide", sec or 0.3, rebuild) end
local function dist(a, b) return sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function pairKey(a, b) return ("%d,%d>%d,%d"):format(floor(a.x), floor(a.y), floor(b.x), floor(b.y)) end
local function len(a, b)
  local d = dist(a, b)
  if d < 3 then return d end
  local k = pairKey(a, b)
  if lens[k] then return lens[k] end
  if not asked[k] then asked[k] = true; queue[#queue + 1] = { k = k, a = a, b = b, inst = RG.inst } end
  return d * RG.ROUND
end
RG.Len = len
local function clock() return debugprofilestop and debugprofilestop() or 0 end
local sliceAt = 0
-- (EverArrow keeps the search's tick while it is paused: anyone else unpacking the walking map then must not pause for it)
local function tick() if worker and coroutine.running() == worker and clock() - sliceAt > 3 then coroutine.yield() end end
local function measure()
  while #queue > 0 do
    local w = table.remove(queue, 1)
    local e = ea()
    local M = e and e.Mesh
    if w.inst == RG.inst and M and M.Path and M.Has and M.Has(w.inst) then
      local _, l = M.Path(w.inst, w.a.x, w.a.y, w.b.x, w.b.y, { az = w.a.z or (M.SpawnZ and M.SpawnZ(w.inst, w.a.x, w.a.y)), tick = tick })
      lens[w.k] = type(l) == "number" and l or dist(w.a, w.b) * RG.ROUND
      lens[pairKey(w.b, w.a)] = lens[pairKey(w.b, w.a)] or lens[w.k]
    end
    tick()
  end
end
-- (measured a few ms a frame, never in a fight; when all of it is known the order is looked at again)
local runner = Q.Worker()
RG.Runner = runner
runner:Hide()
runner:SetScript("OnUpdate", function(self)
  if InCombatLockdown and InCombatLockdown() then return end
  sliceAt = clock()
  worker = worker or coroutine.create(measure)
  local ok, err = coroutine.resume(worker)
  if coroutine.status(worker) == "dead" then
    worker = nil
    if not ok then Q:Debug("run guide: " .. tostring(err)) end
    if #queue == 0 then
      self:Hide()
      soon(0.1)
    end
  end
end)
local function kick() if #queue > 0 then runner:Show() end end

-- ------------------------------------------------------------------ the bosses and what opens the way
local function entry() return Q.Bosses and Q.Bosses:Current() end
local function area()
  local e = entry()
  return e and e.area or D.INSTANCE_AREA[RG.inst], e
end
-- dead in this run (notes.seen: when): Runs.lua's record or EverArrow's. EverArrow keeps its kills up to two hours: those of a run before this
-- one (notes.old) don't count, nor a boss you took the tick off in the boss tracker
local function arrowDead(name)
  local e = ea()
  local ok, dead = pcall(function() return e.Dungeon.IsDead(name) end)
  return ok and dead == true
end
local function killed(name, enc)
  local n = state()
  local a = area()
  if a and Q.Bosses and Q.Bosses:Killed(a, name) then n.seen[name] = n.seen[name] or now(); n.old[name] = nil; return true end
  -- (Runs starts its record anew when the copy number changes, in the middle of a run too: what was dead stays dead)
  if n.seen[name] then return true end
  if not (arrowDead(name) or enc and arrowDead(enc)) then n.old[name] = nil; return false end
  return not n.old[name]
end
-- the tick taken off by hand (the boss tracker): he's alive again, whatever EverArrow has
function RG.Untick(name)
  if not (RG.inst and Q.char and type(name) == "string") then return end
  local n, k = state(), name:lower()
  for b in pairs(n.seen) do if b:lower() == k then n.seen[b] = nil end end
  n.old[name] = true
end
local function npcOf(name, spec, inst)
  if spec.npc then return spec.npc end
  inst = inst or RG.inst
  local e = ea()
  for _, b in ipairs(e and type(e.DBOSSES) == "table" and e.DBOSSES[inst] or {}) do if b[1] == name and b[2] ~= 0 then return b[2] end end
  local known = Q.Bosses and Q.Bosses.CreatureIn and Q.Bosses.CreatureIn(inst, name)
  if known then return known end
  -- (the one of that name that stands in here)
  local ids = D:NPCByName(name) or {}
  for _, id in ipairs(ids) do for _, g in ipairs(D.db.spw and D.db.spw["c" .. id] or {}) do if g[1] == inst then return id end end end
  return ids[1]
end
-- the bosses of a dungeon (or of one of its wings) in walking order, wherever you are: { { name, nid, extra = not in every run }, ... }, the name
-- of the last one when the dungeon is too big to clear; nil without a script
function RG.Bosses(area, wing)
  local inst
  for i, a in pairs(D.INSTANCE_AREA) do if a == area and RG.PLAN[i] then inst = i end end
  if not inst then return nil end
  local out, have, last = {}, {}, nil
  for _, part in ipairs(RG.PLAN[inst]) do
    if wing == nil or part[1] == wing then
      for k = 2, #part do
        local spec = part[k]
        if type(spec) == "string" then spec = { spec } end
        if spec[1] and not have[spec[1]] and not (spec.faction and spec.faction ~= Q.player.faction) then
          have[spec[1]] = true
          local extra = (spec.rare or spec.need or spec.quest or spec.class) and true or nil
          out[#out + 1] = { name = spec[1], nid = npcOf(spec[1], spec, inst), extra = extra, spec = spec }
          if part.big and not extra then last = spec[1] end
        end
      end
    end
  end
  if #out == 0 then return nil end
  return out, last
end
local function place(spec, nid, name)
  if spec.at then return { x = spec.at[1], y = spec.at[2], key = nid and "c" .. nid or nil } end
  local p = spec.k and spots(spec.k)[1] or nid and spots("c" .. nid)[1]
  if p then return p end
  -- (nobody knows his spot: the room his fight was seen in, when EverArrow has noted one)
  local e = ea()
  if name and e and e.Dungeon.BossSpot and e.Dungeon.State and e.Dungeon.State() then
    local ok, x, y = pcall(e.Dungeon.BossSpot, { name = name })
    if ok and type(x) == "number" and type(y) == "number" then return { x = x, y = y, key = nid and "c" .. nid or nil } end
  end
end
-- { kind = "boss" | "event", id, name / text, nid, spec, x, y, key, order } of a part, all of them
local function stopsOf(part)
  local out = {}
  for k = part[1] and type(part[1]) == "string" and part.plan and 2 or 1, #part do
    local spec = part[k]
    if type(spec) == "string" then spec = { spec } end
    local s = { spec = spec, order = #out + 1, qs = {} }
    if spec.do_ then
      s.kind, s.id, s.text = "event", "e:" .. spec.id, spec.do_
      local p = place(spec)
      if p then s.x, s.y, s.key = p.x, p.y, p.key end
    else
      s.kind, s.id, s.name = "boss", "b:" .. spec[1], spec[1]
      s.nid = npcOf(spec[1], spec)
      local p = place(spec, s.nid, spec[1])
      if p then s.x, s.y = p.x, p.y; s.key = s.nid and "c" .. s.nid or p.key end
    end
    out[#out + 1] = s
  end
  -- what each door / lever / gong leads to: that boss's place in the list (nil: nothing after it)
  for _, s in ipairs(out) do
    if s.kind == "event" then
      for _, b in ipairs(out) do
        if b.kind == "boss" and (s.spec.opens and b.name == s.spec.opens or not s.spec.opens and b.order > s.order) then s.opens = b.order; break end
      end
    end
  end
  return out
end
local partCache = {}
-- the parts of this dungeon: { { key, title = shown name (nil: the whole dungeon), door, any, big, stops } }
local function parts()
  local l = partCache[RG.inst]
  if l then return l end
  l = {}
  local plan = RG.PLAN[RG.inst]
  if plan then
    for i, p in ipairs(plan) do
      p.plan = true
      l[i] = { key = p[1], title = p[1] ~= "all" and p[1] or nil, door = p.door, any = p.any, big = p.big, own = p.own, also = p.also, stops = stopsOf(p) }
    end
    partCache[RG.inst] = l
    return l
  end
  -- (no script: the game's own order of its bosses)
  local _, e = area()
  local names = {}
  for _, b in ipairs(e and Q.Bosses:List(e) or {}) do names[#names + 1] = b.name end
  if #names == 0 then
    local E = ea()
    for _, b in ipairs(E and type(E.DBOSSES) == "table" and E.DBOSSES[RG.inst] or {}) do names[#names + 1] = b[1] end
  end
  l[1] = { key = "all", stops = stopsOf(names) }
  -- (kept only once there is a list: a dungeon nobody has recorded yet fills up as you fight)
  if #names > 0 then partCache[RG.inst] = l end
  return l
end
RG.Parts = parts

-- the way in you came by: its spot, its number in EverArrow's list
local function door()
  local notes = state()
  if notes.door then return notes.door, notes.door.n end
  local e = ea()
  local DG = e and e.Dungeon
  if not (DG and DG.Arrival) then return nil end
  -- (EverArrow put you at the door a moment ago; else the one it would put you at)
  local st = DG.State and DG.State()
  local an = st and st.inst == RG.inst and st.anchor
  local p = an and an.why == "came in at the door" and { x = an.x, y = an.y, z = an.z } or nil
  if not p then
    local ok, a = pcall(function() return DG.Arrival(RG.inst, DG.CameBy and DG.CameBy(RG.inst) or nil) end)
    if not (ok and type(a) == "table" and a[1] and a[2]) then return nil end
    p = { x = a[1], y = a[2], z = a[3] }
  end
  local bd
  for i, d in ipairs(DG.ARRIVE and DG.ARRIVE[RG.inst] or {}) do
    local dd = (d[1] - p.x) ^ 2 + (d[2] - p.y) ^ 2
    if dd < 80 * 80 and (not bd or dd < bd) then p.n, bd = i, dd end
  end
  notes.door = p
  return p, p.n
end
-- which part of the dungeon a spot belongs to: the one of the boss next to it -> { [part number] = true }, that boss's order
local function partAt(x, y, key)
  local at, best = {}, nil
  local mine
  for i, p in ipairs(parts()) do if key and p.own and p.own[key] then mine = i end end
  for i, p in ipairs(parts()) do
    for _, s in ipairs(mine and mine ~= i and {} or p.stops) do
      if s.kind == "boss" and s.x then
        local d = (s.x - x) ^ 2 + (s.y - y) ^ 2
        if not best or d < best - 1 then at, best = { [i] = s.order }, d
        elseif d < best + 1 then at[i] = at[i] or s.order end
      end
    end
  end
  return at
end

-- ------------------------------------------------------------------ your quests inside
local function sources(l)
  if l.kind == "kill" or l.kind == "use" then return { l.key }, {} end
  local out, chance = {}, {}
  if l.kind == "loot" then
    for _, s in ipairs(D:ItemSources(tonumber(l.key:sub(2))) or {}) do if not s.vendor then out[#out + 1] = s.key; chance[s.key] = s.chance or 0 end end
  end
  return out, chance
end
-- "Ragefire Trogg  3/8" of a quest's line: the game's own words when it tells them
local function lineText(id, m, li)
  local l, e = m.lines[li], QS.log[id]
  local o = e and P.MatchObjectives(id, m, e)[li]
  if o and type(o.text) == "string" and not Q.Secret(o.text) and o.text ~= "" then return o.text end
  return l.name or ""
end
local function title(id)
  local i = QS:Info(id)
  return i and i.title or QS.log[id] and QS.log[id].title or "?"
end
local function skipped(id) return Q.char.skipped and Q.char.skipped[id] end
-- your settings on what to pick up. (Not the "dungeon quests" one: that keeps dungeons off the route, and you're in one)
local function declined(id)
  if P.Unguided() then return true end
  local pr, kind = Q.prefs, P.Kind(id)
  if kind == "escort" then return pr.escort == false end
  if kind == "pvp" then return pr.pvp ~= true end
  local S = Q.Secrets
  if kind == "secret" and not (S and S.Wanted and S.Wanted()) then return true end
  return S ~= nil and S.Hidden ~= nil and S.Hidden(id) and true or false
end
-- a quest of this very dungeon? (one with wings: only where it isn't another wing's to say - then nobody claims it)
local function ofHere(id)
  local a, e = area()
  local x = D:QuestExtra(id)
  local yes = a ~= nil and x ~= nil and x[11] == a
  for _, q in ipairs(not yes and e and e.quests or {}) do if q == id then yes = true end end
  return yes and not (#parts() > 1 and RG.inst and Q.Dungeons.WingNamesOfQuest(RG.inst, id) ~= nil)
end
-- is one of them known to stand outside, or one of the bosses in here? (then nothing of it is come across on the way)
local bossIn                          -- { ["c1853"] = { [289] = true } }: the bosses of every dungeon
local function elsewhere(keys)
  if not bossIn and D.db.inst then
    bossIn = {}
    for inst, x in pairs(D.db.inst) do for _, b in ipairs(x.b or {}) do for _, n in ipairs(b.n or {}) do
      local k = "c" .. n
      bossIn[k] = bossIn[k] or {}; bossIn[k][inst] = true
    end end end
  end
  for _, k in ipairs(keys) do
    if bossIn and bossIn[k] and not bossIn[k][RG.inst] then return true end
    for _, g in ipairs(D.db.spw and D.db.spw[k] or {}) do if g[1] ~= RG.inst then return true end end
    for _, p in ipairs(parts()) do
      for _, b in ipairs(p.stops) do if b.kind == "boss" and (b.nid and "c" .. b.nid == k or b.spec.k == k) then return true end end
    end
  end
  return false
end
local questMemo
-- -> work = { { id, li, text, keys, list = spots, trigger } }, hand = { { id, spot } }, take = { { id, spot } }
local function quests()
  -- (asked twice for one build: where most of your quests are, then the stops)
  local t = GetTime and GetTime() or 0
  if questMemo and questMemo.t == t and questMemo.log == QS.log and questMemo.inst == RG.inst then return questMemo[1], questMemo[2], questMemo[3] end
  local work, hand, take = {}, {}, {}
  for id, e in pairs(QS.log) do
    if not e.failed and not skipped(id) then
      local info = QS:Info(id)
      if e.complete then
        for _, k in ipairs(info and info.enders or {}) do
          local p = spots(k)[1]
          if p then hand[#hand + 1] = { id = id, spot = p }; break end
        end
      else
        local m = P.Meta(id)
        -- (looked at before you had it - a dungeon quest while dungeons aren't routed: it counts now)
        if not m and not RG.retried[id] then RG.retried[id] = true; P.ForgetMeta(id); m = P.Meta(id) end
        local open = m and m.lines and P.OpenLines(id, m, nil, true) or {}
        -- (one of this dungeon's that nobody knows a place for is still yours to do: "Not guiding me through quests at all in ruins of
        -- lordaeron", 2026-12-26 - said in the game's own words, `loose`)
        local mine = ofHere(id)
        local told = {}
        if mine and m and m.lines then local _, by = P.MatchObjectives(id, m, e); told = by or told end
        for li, l in ipairs(m and m.lines or {}) do
          if open[li] then
            local w = { id = id, li = li, text = lineText(id, m, li), list = {}, inside = m.dungeon ~= nil }
            w.keys, w.chance = sources(l)
            for _, k in ipairs(w.keys) do for _, p in ipairs(spots(k)) do w.list[#w.list + 1] = p end end
            if l.kind == "explore" then for _, p in ipairs(D:TriggerPoints(id) or {}) do if p.i == RG.inst then w.list[#w.list + 1] = { x = p.x, y = p.y, key = l.key } end end end
            -- (bought, or only ever had outside: not in here)
            if mine and #w.list == 0 and l.kind ~= "buy" and not elsewhere(w.keys) then
              local sold = l.kind == "explore" and #(D:TriggerPoints(id) or {}) > 0
              for _, s in ipairs(#w.keys == 0 and l.kind == "loot" and l.key and D:ItemSources(tonumber(l.key:sub(2))) or {}) do sold = sold or s.vendor ~= nil and s.vendor ~= false end
              w.loose = not sold or nil
            end
            if #w.keys > 0 or #w.list > 0 or w.loose then work[#work + 1] = w end
          end
        end
        if mine then
          -- (what the database has no line for)
          for i, o in ipairs(e.objectives or {}) do
            if not o.finished and not told[i] and type(o.text) == "string" and not Q.Secret(o.text) and o.text ~= "" then
              work[#work + 1] = { id = id, li = 100 + i, text = o.text, list = {}, keys = {}, chance = {}, inside = true, loose = true }
            end
          end
        end
      end
    end
  end
  for _, id in ipairs(giversHere()) do
    local info = not QS.log[id] and not QS:IsDone(id) and not skipped(id) and QS:Info(id)
    -- (a holiday's: only while the route does that holiday)
    local EV = Q.Events
    if info and not info.repeatable and not declined(id) and not (info.event and not (EV and EV.InRoute(info.event))) and not (EV and EV.Locked and EV.Locked(id)) and QS:Available(id) then
      for _, k in ipairs(info.givers or {}) do
        local p = spots(k)[1]
        if p then take[#take + 1] = { id = id, spot = p }; break end
      end
    end
  end
  local function byId(a, b) if a.id ~= b.id then return a.id < b.id end return (a.li or 0) < (b.li or 0) end
  table.sort(work, byId); table.sort(hand, byId); table.sort(take, byId)
  questMemo = { work, hand, take, t = t, log = QS.log, inst = RG.inst }
  return work, hand, take
end

-- ------------------------------------------------------------------ what a boss is worth to you
local worthCache = {}
-- { up = { { item, pct } ... }, reals = n }; asks again while the game still loads the items
local function worth(nid)
  local w = worthCache[nid]
  if w and not (w.pending and (GetTime and GetTime() or 0) - w.t > 1) then return w end
  w = { up = {}, t = GetTime and GetTime() or 0 }
  for _, d in ipairs(Q.Bosses.NpcDrops(nid)) do
    local rec = D:Item(d[1])
    if d[2] >= 0.03 and rec and (rec[2] or 0) >= 2 then
      local ok, gain, pct = pcall(Q.Gear.Upgrade, Q.Gear, d[1])
      if ok and gain == nil then w.pending = true
      elseif ok and gain > 0 and (pct or 0) >= 1 then w.up[#w.up + 1] = { item = d[1], pct = pct, gain = gain } end
    end
  end
  table.sort(w.up, function(a, b) if a.gain ~= b.gain then return a.gain > b.gain end return a.item < b.item end)
  worthCache[nid] = w
  if w.pending and not RG.waiting and (RG.tries or 0) < 8 then
    RG.tries, RG.waiting = (RG.tries or 0) + 1, true
    Q.After(1.5, function() RG.waiting = nil; rebuild() end)
  end
  return w
end
local function reals(nid)
  local F = Q.Farm
  if not (F and F.DUNGEONS and nid) or (Q.player.level or 1) < 60 then return 0 end
  for _, d in ipairs(F.DUNGEONS) do
    for _, n in ipairs(d.bosses) do if n == nid then return F.Today().done[nid] and 0 or F.Gives(d, nid) end end
  end
  return 0
end
-- every boss, or only those you need something from (nil: every boss, but in a very big dungeon only what you need)
function RG.Every(part)
  if Q.char.runEvery ~= nil then return Q.char.runEvery end
  return not (part and part.big)
end

-- ------------------------------------------------------------------ which part you're doing
-- a dungeon that asks (user 2026-12-24: "When entering black rock spire the route planner needs to prompt the user if they are doing lower or
-- upper as there is no way to tell")
local function asks() local p = RG.inst and RG.PLAN[RG.inst]; return p ~= nil and p.ask == true end
local function isBoss(b, name) return b.kind == "boss" and (b.name == name or b.spec.enc == name or b.nid ~= nil and D:LocalName("c" .. b.nid) == name) end
-- the one part that has this boss, or nil
local function partOf(name)
  local only
  for i, p in ipairs(parts()) do for _, b in ipairs(p.stops) do if isBoss(b, name) then if only and only ~= i then return nil end; only = i end end end
  return only
end
-- the part of the boss that died last in this run, or nil
local function fallen()
  local n, pn, at = state(), nil, nil
  for i, p in ipairs(parts()) do
    for _, b in ipairs(p.stops) do
      if b.kind == "boss" and killed(b.name, b.spec.enc) then
        local t = n.seen[b.name] or 0
        if not at or t > at then pn, at = i, t end
      end
    end
  end
  return pn
end
-- true while nobody knows which part it is: no answer, and none of its bosses dead
function RG.Asking()
  if not (asks() and Q.char and Q.char.surveyDone and D:Ready()) then return false end
  local s = state()
  return not (s.part and parts()[s.part]) and not (s.last and partOf(s.last)) and not fallen()
end
function RG.Part()
  local l, s = parts(), state()
  if #l == 1 then return l[1], 1 end
  if s.part and l[s.part] then return l[s.part], s.part end
  -- the boss killed last (since you came in), when only one part has him
  if s.last then
    local only
    for i, p in ipairs(l) do for _, b in ipairs(p.stops) do if b.name == s.last then only = only and 0 or i end end end
    if only and only > 0 then return l[only], only end
  end
  local f = asks() and fallen()
  if f then return l[f], f end
  local _, n = door()
  local byDoor
  for i, p in ipairs(l) do for _, d in ipairs(p.door or {}) do if d == n then byDoor = i end end end
  if byDoor and not l[byDoor].any then return l[byDoor], byDoor end
  local wing = Q.Dungeons and Q.Dungeons.WingHere and Q.Dungeons.WingHere(RG.inst)
  for i, p in ipairs(l) do if wing and wing.short == p.key then return p, i end end
  -- (summoned in: next to which boss EverArrow takes you to be)
  if not n and l[1].door then
    local e = ea()
    local st = e and e.Dungeon.State and e.Dungeon.State()
    local an = st and st.inst == RG.inst and st.anchor
    if an then
      local one, two = next(partAt(an.x, an.y))
      if one and next(partAt(an.x, an.y), one) == nil and two then return l[one], one end
    end
  end
  -- the part most of your quests are in
  local count, best = {}, nil
  local work, hand = quests()
  local function add(x, y, key) for i in pairs(partAt(x, y, key)) do count[i] = (count[i] or 0) + 1 end end
  for _, w in ipairs(work) do if w.list[1] then add(w.list[1].x, w.list[1].y, w.list[1].key) end end
  for _, h in ipairs(hand) do add(h.spot.x, h.spot.y, h.spot.key) end
  for i = 1, #l do if (count[i] or 0) > (best and count[best] or 0) then best = i end end
  best = best or byDoor or 1
  return l[best], best
end

-- ------------------------------------------------------------------ bosses that only come under a condition (user 2026-12-23:
-- "some require special condition to do/be summoned, like quests, or specific items, that should be worked in aswell")
local UNITS = { "party1", "party2", "party3", "party4" }
local function short(n) return type(n) == "string" and not Q.Secret(n) and (n:match("^[^%s%-]+") or n) or nil end
-- what the others in your group have told (Questicus to Questicus): name -> { [item] = n }
RG.mates = {}
local function units()
  local out = {}
  for _, u in ipairs(UNITS) do if UnitExists and UnitExists(u) then out[#out + 1] = u end end
  return out
end
-- who is on a quest: "you", a member's name, or nil; the second: false when the game doesn't tell about somebody
local function onQuest(id)
  if QS.log[id] then return "you", true end
  local f, sure = C_QuestLog and C_QuestLog.IsUnitOnQuest, true
  for _, u in ipairs(units()) do
    local ok, on = false, nil
    if f then ok, on = pcall(f, u, id) end
    if not ok or Q.Secret(on) or on == nil then sure = false
    elseif on == true or on == 1 then return short(UnitName(u)) or "?", true end
  end
  return nil, sure
end
local function classHere(list)
  for _, k in ipairs(list) do if k == Q.player.class then return true end end
  for _, u in ipairs(units()) do
    local ok, _, cls = pcall(UnitClass, u)
    if ok and not Q.Secret(cls) then for _, k in ipairs(list) do if k == cls then return true end end end
  end
  return false
end
-- one of the things a boss needs: { ids, n = how many, have, who = "you" / a member / nil, ok }
local function bring(need)
  local ids = type(need.item) == "table" and need.item or { need.item }
  local want, who, all = need.n or 1, nil, 0
  local S = Q.Party
  -- (one of several: each kind counts once, whoever has it - three times the same key opens one postbox)
  for _, id in ipairs(ids) do
    local n = P.ItemCount(id)
    if n > 0 then who = "you" end
    for name, l in pairs(RG.mates) do
      if (l[id] or 0) > 0 and (not (S and S.InGroup) or S.InGroup(name)) then n = n + l[id]; who = who or name end
    end
    all = all + (#ids > 1 and min(1, n) or min(want, n))
  end
  return { need = need, ids = ids, id = ids[1], n = want, have = min(all, want), who = who, ok = all >= want }
end
-- a boss's condition -> { state = "ok" / "missing" / "no" (never for this group), needs = { ... }, quest = { id, who, sure } }
function RG.Check(spec)
  local r = { state = "ok", needs = {} }
  if spec.faction and spec.faction ~= Q.player.faction or spec.class and not classHere(spec.class) then r.state = "no"; return r end
  if spec.quest then
    local who, sure = onQuest(spec.quest)
    r.quest = { id = spec.quest, who = who, sure = sure }
    if not who then r.state = "missing" end
  end
  for i, n in ipairs(spec.need or {}) do
    r.needs[i] = bring(n)
    if not r.needs[i].ok then r.state = "missing" end
  end
  -- (called: what called him may be used up - a dungeon's own notes, so only for its own bosses)
  local n = (spec.need or spec.quest) and RG.inst and Q.char and RG.Mine(spec) and state()
  if n then
    n.met = n.met or {}
    local id = "call:" .. spec[1]
    local begun = n.ev[id] or n.count and (n.count[id] or 0) > 0
    if r.state == "ok" then
      if r.needs[1] then n.met[spec[1]] = r.needs[1].who or "you" end
    else
      local m = n.met[spec[1]]
      local S = Q.Party
      -- (somebody's who left the group: gone with him, unless he has used it)
      if begun or m and (m == "you" or not (S and S.InGroup) or S.InGroup(m)) then r.state, r.needs, r.quest, r.used = "ok", {}, nil, true end
    end
  end
  return r
end
-- one of the bosses of the dungeon you're in
function RG.Mine(spec)
  for _, part in ipairs(RG.PLAN[RG.inst] or {}) do for _, b in ipairs(part) do if b == spec then return true end end end
  return false
end
-- where one of the things comes from: { name, chance, quest, x, y, key, boss } (x, y: in here)
function RG.Source(need)
  local q = need.quest
  if type(q) == "table" then q = q[Q.player.class] or select(2, next(q)) end
  local key, chance = need.k, nil
  local id = type(need.item) == "table" and need.item[1] or need.item
  if q and not key then
    local r = D.db.quest[q]
    return { quest = q, name = r and D:Quest(q)[1] or nil }
  end
  for _, s in ipairs(D:ItemSources(id) or {}) do
    if not key or s.key == key then key, chance = s.key, s.chance; break end
  end
  if not key then return {} end
  local p = RG.inst and spots(key)[1]
  local out = { name = D:Name(key), key = key, chance = key:sub(1, 1) == "c" and (chance or 0) > 0 and chance or nil, x = p and p.x, y = p and p.y }
  if RG.inst then for _, b in ipairs((RG.Part()).stops) do if b.kind == "boss" and b.key == key then out.boss = b.name end end end
  return out
end
-- what you have of the things this dungeon's bosses need, told to the group; "J" asks the others
local toldSig, askLater
local function tell(force)
  local S = Q.Party
  if not (RG.inst and S and S.Send and RG.PLAN[RG.inst]) then return end
  local out, seen, any = {}, {}, false
  for _, part in ipairs(RG.PLAN[RG.inst]) do
    for _, b in ipairs(part) do
      for _, n in ipairs(type(b) == "table" and b.need or {}) do
        any = true
        for _, id in ipairs(type(n.item) == "table" and n.item or { n.item }) do
          local c = not seen[id] and P.ItemCount(id) or 0
          seen[id] = true
          if c > 0 then out[#out + 1] = id .. "x" .. min(c, 99) end
        end
      end
    end
  end
  local sig = table.concat(out, ",")
  if not any or not force and sig == toldSig then return any end
  -- (the game takes no messages in a fight: said again after it)
  toldSig = S.Send("I:" .. sig) and sig or nil
  return any
end
local function askOthers() local S = Q.Party; askLater = RG.inst ~= nil and S ~= nil and S.Send ~= nil and not S.Send("J") or nil end
RG.Tell = tell
function RG.OnParty(who, text)
  if type(who) ~= "string" then return end
  -- (however often they ask: one answer in 8 seconds)
  if text == "J" then
    local t = GetTime and GetTime() or 0
    Q.Throttle("runanswer", max(0.5 + (random and random() or 0.5), 8 - (t - (RG.answered or -99))), function() RG.answered = GetTime and GetTime() or 0; tell(true) end)
    return
  end
  local l = {}
  for id, n in text:sub(3):gmatch("(%d+)x(%d+)") do l[tonumber(id)] = min(tonumber(n), 99) end
  RG.mates[who] = next(l) and l or nil
  if RG.inst then Q.Throttle("runguide", 0.3, function() if RG.On() then P:Build() end; if Q.RunWindow then Q.RunWindow.Soon() end end) end
end

-- ------------------------------------------------------------------ the stops left, in order
local function condition(spec)
  if spec.without and P.ItemCount(spec.without) > 0 then return false end
  return RG.Check(spec).state == "ok"
end
local function spread(list)
  local n, x, y = #list, 0, 0
  for _, p in ipairs(list) do x, y = x + p.x, y + p.y end
  x, y = x / n, y / n
  local r = 0
  for _, p in ipairs(list) do r = max(r, sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2)) end
  return r
end
local function nearest(list, at)
  local best, bd
  for _, p in ipairs(list) do
    local d = at and dist(p, at) or 0
    if not bd or d < bd then best, bd = p, d end
  end
  return best
end
-- put q into seq where it adds the least walking (not before what opens the way to it)
local function insert(seq, q, at)
  local best, where
  local function spotBefore(k) for j = k, 1, -1 do if seq[j].x then return seq[j] end end return at end
  local function spotAfter(k) for j = k, #seq do if seq[j].x then return seq[j] end end end
  -- (an escort walks out with you: when the rest is done)
  if q.last then seq[#seq + 1] = q; return end
  local from = 1
  if q.after then for k, s in ipairs(seq) do if s.order and s.order <= q.after then from = k + 1 end end end
  -- (nobody knows where: his place in the list)
  if not q.x then
    local to = #seq + 1
    for k = #seq, from, -1 do if seq[k].order and q.order and seq[k].order > q.order then to = k end end
    table.insert(seq, to, q)
    return
  end
  for k = from, #seq + 1 do
    local a, b = spotBefore(k - 1), spotAfter(k)
    local add = (a and len(a, q) or 0) + (b and len(q, b) - (a and len(a, b) or 0) or 0)
    if not best or add < best - 1 then best, where = add, k end
  end
  table.insert(seq, where or (#seq + 1), q)
end

-- -> the stops left in order, what is done on the way ({ text, id }), the part, its number, bosses dead, bosses in all
function RG.Left()
  local s = state()
  local part, pn = RG.Part()
  local at = s.at
  if not at then
    local e = ea()
    local st = e and e.Dungeon.State and e.Dungeon.State()
    at = st and st.inst == RG.inst and st.anchor or door()
    s.at = at and { x = at.x, y = at.y, z = at.z } or nil
    at = s.at
  end
  -- what's dead, and how far you are
  local far, dead, all = 0, 0, 0
  local bosses = {}
  for _, b in ipairs(part.stops) do
    if b.kind == "boss" then
      b.qs, b.dead = {}, killed(b.name, b.spec.enc)
      -- (one who was called: what called him is used up)
      if not b.spec.rare and (b.dead or condition(b.spec)) then all = all + 1; if b.dead then dead = dead + 1 end end
      if b.dead and not b.spec.rare and not b.spec.free then far = max(far, b.order) end
      if b.nid then bosses["c" .. b.nid] = b end
      if b.spec.k and b.spec.k:sub(1, 1) == "c" and not bosses[b.spec.k] and b.name == "Sneed" then bosses[b.spec.k] = b end
    end
  end
  -- your quests: on a boss, a spot of its own, or on the way
  local extra, way = {}, {}
  local work, hand, take = quests()
  -- (Dire Maul only for its library: the key, or the ledge and the lorekeepers - Library.lua)
  local errand = Q.Library and Q.Library.Stops(part, hand, take)
  if errand then
    local seq, n = {}, #errand.fixed
    -- (after what comes first, whatever the straight line says)
    for _, q in ipairs(errand.extra) do insert(seq, q, errand.fixed[n] or at) end
    for i = n, 1, -1 do table.insert(seq, 1, errand.fixed[i]) end
    kick()
    return seq, way, part, pn, dead, all
  end
  local function here(x, y, key) local a = partAt(x, y, key); if next(a) == nil then return true, 0 end return a[pn] ~= nil, a[pn] end
  -- (what opens the way to the boss next to it comes first; and that boss himself, when it's right beside him)
  local function after(order, x, y)
    local o
    for _, b in ipairs(part.stops) do
      if b.kind == "event" and b.order < (order or 0) then o = b.order end
      if b.kind == "boss" and b.order == order and b.x and (b.x - x) ^ 2 + (b.y - y) ^ 2 < 40 * 40 then o = b.order end
    end
    return o
  end
  for _, w in ipairs(work) do
    local text = c(GOLD, title(w.id)) .. c(DIM, ": ") .. c(WHITE, w.text)
    local onBoss, others, top, best = false, {}, 0, 0
    for _, k in ipairs(w.keys) do
      local b = bosses[k]
      if b then onBoss = onBoss or not b.dead; top = max(top, w.chance[k] or 0)
      elseif spots(k)[1] then best = max(best, w.chance[k] or 0) end
    end
    for _, p in ipairs(w.list) do
      if not bosses[p.key] then local mine = here(p.x, p.y, p.key); if mine then others[#others + 1] = p end end
    end
    -- (a boss has it: him - unless the others in here drop it about as well: then it's no reason to go to him)
    local common = #others > 0 and best > 0 and best >= top * 0.5
    if not common then
      for _, k in ipairs(w.keys) do local b = bosses[k]; if b then b.qs[#b.qs + 1] = { id = w.id, text = text } end end
    end
    if #others > 0 and (not onBoss or common) then
      local id = "q:" .. w.id .. ":" .. w.li
      -- (a quest of the world outside that can be done in here too: only what you come across)
      if w.inside and (#others <= RG.FEW or spread(others) <= RG.CLOSE) then
        local p = nearest(others, at)
        local _, order = here(p.x, p.y, p.key)
        -- (two things in one place are one stop)
        local same
        for _, q in ipairs(extra) do if q.kind == "quest" and not s.skip[q.id] and not s.skip[id] and (q.x - p.x) ^ 2 + (q.y - p.y) ^ 2 <= RG.SAME ^ 2 then same = q; break end end
        if same then
          if not (same.qid == w.id and same.text == w.text) then same.more[text] = w.id end
          same.also = same.also or {}; same.also[#same.also + 1] = id
        else extra[#extra + 1] = { kind = "quest", id = id, more = {}, qid = w.id, text = w.text, x = p.x, y = p.y, key = p.key, after = after(order, p.x, p.y) } end
      else
        way[#way + 1] = { kind = "way", id = id, qid = w.id, text = w.text, line = text, list = others, inside = w.inside }
      end
    elseif w.loose then
      way[#way + 1] = { kind = "way", id = "q:" .. w.id .. ":" .. w.li, qid = w.id, text = w.text, line = text, list = {}, inside = true }
    end
  end
  -- (the focus: the quest, or what it still needs. P.focusSet is from the last route outside)
  local fq = (P.sync and P.sync.focus) or Q.char.focus
  local fs = fq and (QS.log[fq] and { [fq] = true } or P.NeedChain(fq)) or {}
  local function first(id) return P.prefer[id] or fs[id] or false end
  for _, h in ipairs(hand) do
    local mine, order = here(h.spot.x, h.spot.y, h.spot.key)
    -- (your focus, in a place this part leads to as well)
    if not mine and first(h.id) and part.also and part.also[h.spot.key] then mine = true end
    if mine then extra[#extra + 1] = { kind = "turnin", id = "t:" .. h.id, qid = h.id, x = h.spot.x, y = h.spot.y, key = h.spot.key, after = after(order, h.spot.x, h.spot.y) } end
  end
  for _, t in ipairs(take) do
    local mine, order = here(t.spot.x, t.spot.y, t.spot.key)
    if mine then extra[#extra + 1] = { kind = "accept", id = "a:" .. t.id, qid = t.id, x = t.spot.x, y = t.spot.y, key = t.spot.key, after = after(order, t.spot.x, t.spot.y),
      last = P.Kind and P.Kind(t.id) == "escort" and t.spot.key:sub(1, 1) == "c" or nil } end
  end
  -- the bosses: every one, or those you need
  local every, seq, passed = RG.Every(part), {}, {}
  -- (somebody brought what calls him: for that)
  local function needed(b) return #b.qs > 0 or b.spec.need ~= nil or (b.nid ~= nil and (reals(b.nid) > 0 or #worth(b.nid).up > 0)) end
  local want, any = {}, false
  for _, b in ipairs(part.stops) do
    if b.kind == "boss" and not b.dead and condition(b.spec) and not s.skip[b.id] then
      local n = needed(b)
      want[b] = every or n
      any = any or n
    end
  end
  -- (nothing you need from any of them, and nothing else to do: then every boss)
  if not every and not any and #extra == 0 then for b in pairs(want) do want[b] = true end end
  local lastBoss = 0
  for _, b in ipairs(part.stops) do if want[b] and not b.spec.free and not (b.spec.rare and b.order < far) then lastBoss = b.order end end
  for _, b in ipairs(part.stops) do
    if b.kind == "event" then
      -- (needed until the boss it leads to, or one behind him, is dead - and only for a boss still to come. One that leads to
      -- nobody, Doan's strongbox, until you say so)
      if not s.ev[b.spec.id] and condition(b.spec) and (not b.opens or b.opens > far and b.opens <= lastBoss) then seq[#seq + 1] = b end
    elseif want[b] then
      if b.order > far then seq[#seq + 1] = b
      elseif not b.spec.rare then
        b.after = nil
        for _, d in ipairs(part.stops) do if d.kind == "event" and d.order < b.order and not b.spec.free then b.after = d.order end end
        passed[#passed + 1] = b
      end
    end
  end
  for _, b in ipairs(passed) do insert(seq, b, at) end
  table.sort(extra, function(a, b) if (a.last or false) ~= (b.last or false) then return not a.last end return a.id < b.id end)
  for _, q in ipairs(extra) do if not s.skip[q.id] then insert(seq, q, at) end end
  -- the quest you focused is handed in (or picked up) in here: that first - after what opens the way there. (Not an escort: he
  -- walks out with you)
  for i = 2, #seq do
    local q = seq[i]
    if (q.kind == "turnin" or q.kind == "accept") and not q.last and first(q.qid) then
      table.remove(seq, i)
      local to = 1
      if q.after then for k, x in ipairs(seq) do if x.order and x.order <= q.after then to = k + 1 end end end
      table.insert(seq, to, q)
      break
    end
  end
  -- what calls him: a stop of its own, right before him
  local k = 1
  while seq[k] do
    local b = seq[k]
    local id = b.kind == "boss" and b.spec.step and "call:" .. b.name
    if id and not s.ev[id] then
      table.insert(seq, k, { kind = "event", id = "e:" .. id, text = b.spec.call, x = b.x, y = b.y, key = b.spec.k or b.key, call = b, n = b.spec.n,
        spec = { id = id, do_ = b.spec.call, talk = b.spec.talk } })
      k = k + 1
    end
    k = k + 1
  end
  -- a thing you asked to be led to: until it's in your bags
  for item in pairs(s.get or {}) do
    local src = not s.ev["get:" .. item] and P.ItemCount(item) < 1 and RG.Source({ item = item, k = s.get[item] }) or nil
    if src and src.x then
      insert(seq, { kind = "event", id = "e:get:" .. item, get = item, text = "", x = src.x, y = src.y, key = src.key, spec = { id = "get:" .. item } }, at)
    end
  end
  -- no boss left: what was to be done on the way is what's left
  local bossLeft = false
  for _, b in ipairs(seq) do if b.kind == "boss" then bossLeft = true end end
  if not bossLeft then
    for _, w in ipairs(way) do
      if w.inside and not s.skip[w.id] then
        local p = nearest(w.list, at)
        insert(seq, { kind = "quest", id = w.id, qid = w.qid, text = w.text, x = p and p.x, y = p and p.y, key = p and p.key, many = p ~= nil or nil }, at)
      end
    end
    way = {}
  end
  kick()
  return seq, way, part, pn, dead, all
end

-- ------------------------------------------------------------------ as steps of the guide
local function room(x, y)
  local e = ea()
  local DG = e and e.Dungeon
  if not (DG and DG.RoomAt and x) then return nil end
  local z = e.Mesh and e.Mesh.SpawnZ and e.Mesh.SpawnZ(RG.inst, x, y) or nil
  local ok, g = pcall(DG.RoomAt, RG.inst, x, y, z)
  local n = ok and type(g) == "table" and g.name or nil
  local R = n and DG.Rooms and DG.Rooms(RG.inst)
  local known = R and R.byName and R.byName[n]
  return known and known.useful and n or nil
end
local function bossName(b) return b.nid and D:LocalName("c" .. b.nid) or b.name end
local function dungeonName()
  local a, e = area()
  local d = a and D:Dungeon(a)
  return d and d[1] or e and e.name or L["the dungeon"], a
end

local function step(stop, text, short, lines, tex, ids)
  local task = { key = "run:" .. stop.id, run = true, done = stop.kind == "event" or stop.kind == "leave", tex = tex, text = text, short = short, lines = lines, why = {} }
  local titles = {}
  for i, id in ipairs(ids or {}) do titles[i] = title(id) end
  return { type = "task", task = task, key = "task:" .. task.key, quests = ids or {}, titles = titles, why = task.why,
    point = stop.x and { i = RG.inst, x = stop.x, y = stop.y, key = stop.key } or nil, stop = stop }
end
local function make(s, way, first)
  local lines, ids, text, short, tex = {}, {}, nil, nil, nil
  local function add(t) lines[#lines + 1] = "  " .. t end
  if s.kind == "boss" then
    local n = bossName(s)
    if s.spec.fights then n = L[s.name]; text, short = L("Win the fights: %s", c("ff9a5a", n)), L("Win the fights: %s", n)
    else text, short = L("Kill %s", c("ff9a5a", n)), L("Kill %s", n) end
    tex = SKULL
    if s.spec.rare then text = text .. c(DIM, " " .. L["(rare: may not be there)"]) end
    for _, q in ipairs(s.qs) do ids[#ids + 1] = q.id; add(QMARK() .. q.text) end
    if s.spec.call and not s.spec.step then add(c(T.HEX.accent, L["Comes when you do this: "]) .. c(DIM, L[s.spec.call])) end
    if s.spec.after then add(c(DIM, L("Comes when %s dies", s.spec.after))) end
    if s.spec.tip then add(c(T.HEX.accent, L["Tip: "]) .. c(DIM, L[s.spec.tip])) end
    local r = reals(s.nid)
    if r > 0 then add(c(GOOD, L("Reals today: %d", r))) end
    if s.nid then
      local up = worth(s.nid).up
      for i = 1, min(3, #up) do
        local name, link = Q.GetItemInfo(up[i].item)
        add(L("Can drop %s", link or c(GOLD, "[" .. (name or D:Name("i" .. up[i].item)) .. "]")) .. c(GOOD, "  " .. Q.Gear.Points(up[i].gain)))
      end
    end
    if not s.x and first then add(c(DIM, L["No spot known in here yet: you'll come across this one on the way."])) end
  elseif s.get then
    local name = Q.GetItemInfo(s.get) or D:Name("i" .. s.get)
    text, short, tex = L("Get %s", c(GOLD, name)), L("Get %s", name), HAND
    add(c(DIM, L["Ticked off when it's in your bags."]))
  elseif s.kind == "event" then
    text, short, tex = c(GOLD, L[s.text]), L[s.text], HAND
    -- (a guide: its steps by number, the ones you ticked off dimmed - the run window folds them open)
    if s.guide then
      local at = RG.GuideAt(s)
      for i, t in ipairs(s.guide) do add(c(i <= at and DIM or i == at + 1 and GOLD or WHITE, i .. ". " .. t)) end
      if s.last then add(c(WHITE, (#s.guide + 1) .. ". " .. s.last)) end
      if s.note then add(c(DIM, s.note)) end
    end
    if s.call then add(L("Then %s comes", c("ff9a5a", bossName(s.call)))) end
    if s.n then add(c(DIM, L("%d of %d done: press Done each time.", state().count and state().count[s.spec.id] or 0, s.n)))
    else add(c(DIM, s.spec.talk and L["Ticked off when you talk to him."] or L["Press Done when it's done."])) end
  elseif s.kind == "turnin" then
    text = L("Turn in %s to %s", c(GOLD, title(s.qid)), c(WHITE, D:Name(s.key)))
    short, tex = L("Turn in %s", title(s.qid)), Q.Guide.ICON.turnin
    ids[1] = s.qid
  elseif s.kind == "accept" then
    text = L("Accept %s from %s", c(GOLD, title(s.qid)), c(WHITE, D:Name(s.key)))
    short, tex = L("Accept %s", title(s.qid)), Q.Guide.ICON.accept
    ids[1] = s.qid
    if s.last then add(c(GOOD, L["Escort: "]) .. c(DIM, L["it starts when you accept it - be ready to follow and keep them alive. Questicus asks first."])) end
  else
    text, short, tex = c(WHITE, s.text) .. c(DIM, " - ") .. c(GOLD, title(s.qid)), s.text .. " - " .. title(s.qid), Q.Guide.ICON.loot
    ids[1] = s.qid
    local more = {}
    for t in pairs(s.more or {}) do more[#more + 1] = t end
    table.sort(more)
    for i, t in ipairs(more) do if i <= 5 then add(QMARK() .. t) end; ids[#ids + 1] = s.more[t] end
    if s.many then add(c(DIM, L["They stand all over the dungeon: this is the nearest one."])) end
    if not s.x and first then add(c(DIM, L["No spot known in here yet: you'll come across this one on the way."])) end
  end
  for _, t in ipairs(s.how or {}) do add(c(DIM, t)) end
  local r = room(s.x, s.y)
  if r then add(c(DIM, L("Where: %s", r))) end
  if first then
    for i = 1, min(4, #way) do add((i == 1 and c(GOLD, L["On the way: "]) or "") .. way[i].line) end
    if #way > 4 then add(c(DIM, L("and %d more", #way - 4))) end
  end
  return step(s, text, short, lines, tex, ids)
end

local lastFirst
-- the run as the route's steps, or nil when it doesn't lead
function RG.Steps()
  if not RG.On() then
    if lastFirst then lastFirst = nil; RG.Share(nil) end
    RG.SharePart()
    return nil
  end
  RG.SharePart()
  if RG.Asking() then
    lastFirst = nil
    RG.Share(nil)
    local name, a = dungeonName()
    local s = step({ kind = "ask", id = "ask" }, L["Which half are you doing?"], L["Which half are you doing?"], { "  " .. c(DIM, L["Right-click this step to choose."]) }, DOOR)
    s.run = { area = a, name = name, dead = 0, all = 0 }
    return { s }
  end
  local notes = state()
  local seq, way, part, pn, dead, all = RG.Left()
  -- the stop that was next is done: that's where you are now (not one you skipped); then the order from there
  local still = false
  for _, s in ipairs(seq) do if lastFirst and s.id == lastFirst.id then still = true end end
  if lastFirst and not still and lastFirst.inst == RG.inst and lastFirst.x and not notes.skip[lastFirst.id] and lastFirst.part == pn
    and (not lastFirst.boss or killed(lastFirst.boss)) and not lastFirst.event then
    notes.at = { x = lastFirst.x, y = lastFirst.y }
    lastFirst = nil
    seq, way, part, pn, dead, all = RG.Left()
  end
  local name, a = dungeonName()
  if part.title then name = name .. " - " .. L[part.title] end
  local run = { area = a, name = name, dead = dead, all = all, part = pn }
  local steps = {}
  for i, s in ipairs(seq) do steps[i] = make(s, way, i == 1) end
  if #steps == 0 then
    -- everything is done: out, with what you hand in outside
    local lines = {}
    for id, e in pairs(QS.log) do if e.complete then lines[#lines + 1] = "  " .. QMARK() .. L("Turn in %s", c(GOLD, title(id))) end end
    table.sort(lines)
    while #lines > 6 do table.remove(lines) end
    if #parts() > 1 and RG.inst ~= 189 then lines[#lines + 1] = "  " .. c(DIM, L["Right-click this step to go on with another part of the dungeon."]) end
    local p = door() or {}
    local text, out
    if Q.Library then text, out = Q.Library.Leave(part) end
    if text then p, lines = out or p, {} end
    steps[1] = step({ kind = "leave", id = "leave", x = p.x, y = p.y }, text or L["Everything here is done: head out"], text or L["Head out"], lines, DOOR)
  end
  for _, s in ipairs(steps) do s.run = run end
  local f = steps[1].stop
  lastFirst = { id = f.id, x = f.x, y = f.y, inst = RG.inst, part = pn, boss = f.kind == "boss" and f.name or nil, event = f.kind == "event" or nil }
  RG.Share(steps)
  return steps
end

-- EverArrow's dungeon map can number the stops (once it has SetStops): Questicus hands it the list
local shared
function RG.Share(steps)
  local e = ea()
  local fn = e and e.Dungeon.SetStops
  if type(fn) ~= "function" then return end
  if not steps then
    if shared then shared = nil; pcall(fn, "Questicus", nil) end
    return
  end
  local list, sig = {}, {}
  for i, s in ipairs(steps) do
    if s.point then
      list[#list + 1] = { n = i, x = s.point.x, y = s.point.y, title = s.task.short, kind = s.stop.kind, key = s.point.key }
      sig[#sig + 1] = i .. s.task.key .. floor(s.point.x) .. "," .. floor(s.point.y)
    end
  end
  sig = table.concat(sig, "|")
  if sig ~= shared then shared = sig; pcall(fn, "Questicus", list) end
end

-- EverArrow is told which part it is (user 2026-12-24: "based on response ever arrow also needs to be told"): its bosses' names, nil while
-- nobody knows. (The arrow and the numbered stops are of that part anyway)
local told
function RG.SharePart()
  local e = ea()
  local fn = e and e.Dungeon.SetPart
  if type(fn) ~= "function" then return end
  local p, n
  if RG.inst and asks() and not RG.Asking() then p, n = RG.Part() end
  local sig = p and RG.inst .. ":" .. n or nil
  if sig == told then return end
  told = sig
  if not p then pcall(fn, "Questicus", nil) return end
  local names = {}
  for _, b in ipairs(p.stops) do if b.kind == "boss" then names[#names + 1] = b.name end end
  pcall(fn, "Questicus", { inst = RG.inst, key = p.key, title = p.title and L[p.title] or nil, bosses = names })
end

-- how far it still is (EverArrow's way from where it last knew you): for the guide's bottom line
function RG.Yards(s)
  local e = ea()
  local f = e and e.Dungeon.Steps
  if not (f and s and P.steps and P.steps[Q.Guide.focus] == s and s.point) then return nil end
  local ok, _, total = pcall(f)
  return ok and type(total) == "number" and floor(total / 10 + 0.5) * 10 or nil
end

-- ------------------------------------------------------------------ what you press
local function again() Q.Guide.focus = 1; P:Build(); Q.Guide:Refresh() end
-- Done (what the game doesn't tell) or Skip (not in this run)
function RG.Next(s)
  s = s or P.steps and P.steps[1]
  if not (s and s.task and s.task.run and RG.On()) then return end
  local notes, stop = state(), s.stop
  if stop.kind == "leave" then RG.Leave(); return end
  if stop.kind == "ask" then if Q.RunWindow then Q.RunWindow.Ask(true) end return end
  if stop.kind == "event" then
    -- (more than once: the kegs, the postboxes)
    if stop.n then
      notes.count = notes.count or {}
      notes.count[stop.spec.id] = (notes.count[stop.spec.id] or 0) + 1
      if notes.count[stop.spec.id] < stop.n then again(); return end
    end
    notes.ev[stop.spec.id] = true
    if stop.x then notes.at = { x = stop.x, y = stop.y } end
    lastFirst = nil
  else
    notes.skip[stop.id] = true
    for _, id in ipairs(stop.also or {}) do notes.skip[id] = true end
  end
  again()
end
-- a stop with a guide (Library.lua): how many of its steps you ticked off
function RG.GuideAt(stop)
  local g = state().guide
  return stop.guide and g and min(#stop.guide, g[stop.id] or 0) or 0
end
-- step k ticked (everything before it is done too), or, ticked already, not done after all; the last one = Done
function RG.GuideTick(s, k)
  local stop = s and s.stop
  if not (stop and stop.guide and stop.guide[k] and RG.On()) then return end
  local at = RG.GuideAt(stop)
  local to = k > at and k or k - 1
  if to >= #stop.guide then RG.Next(s); return end
  local n = state()
  n.guide = n.guide or {}
  n.guide[stop.id] = to
  again()
end
function RG.Leave()
  if RG.inst then state().left = true end
  P:Reset()
  Q.Guide.focus = 1
  P:BuildAsync()
  Q.Guide:Refresh()
end
function RG.SetPart(i)
  state().part = i; state().at = nil; lastFirst = nil
  RG.SharePart()
  again()
  if Q.RunWindow then Q.RunWindow.Ask(); Q.RunWindow.Soon(0.02) end
end
-- { { n = part number, title, bosses, first = name, quests = how many of yours }, ... } to choose from
function RG.Choices()
  local out, mine = {}, {}
  local work, hand = quests()
  local function add(id, p) for i in pairs(partAt(p.x, p.y, p.key)) do mine[i] = mine[i] or {}; mine[i][id] = true end end
  for _, w in ipairs(work) do if w.inside then for _, p in ipairs(w.list) do add(w.id, p) end end end
  for _, h in ipairs(hand) do add(h.id, h.spot) end
  for i, p in ipairs(parts()) do
    local o = { n = i, title = p.title and L[p.title] or "?", bosses = 0, quests = 0 }
    for _, b in ipairs(p.stops) do
      if b.kind == "boss" and not b.spec.need and not b.spec.rare then o.bosses = o.bosses + 1; o.first = o.first or bossName(b) end
    end
    for _ in pairs(mine[i] or {}) do o.quests = o.quests + 1 end
    out[i] = o
  end
  return out
end
function RG.SetEvery(v) Q.char.runEvery = v; again() end
function RG.BringBack() local s = state(); wipe(s.skip); wipe(s.ev); s.count, s.get, s.guide = nil, nil, nil; again() end
-- a new run (the boss tracker's button, the game's reset message): nothing is done yet. What EverArrow still has as dead is
-- the run before
function RG.NewRun()
  Q.char.runNotes = nil
  lastFirst = nil
  if not RG.inst or not D:Ready() then return end
  local n = state()
  for _, p in ipairs(parts()) do for _, b in ipairs(p.stops) do if b.kind == "boss" and arrowDead(b.name) then n.old[b.name] = true end end end
  soon()
  if asks() and Q.RunWindow then Q.RunWindow.AskAgain() end
end
-- the menu instead: nothing leads until you walk in again, choose this dungeon, or the next run (all: also the window that only keeps the
-- bosses, with the run guide switched off)
function RG.Quit(all) if RG.On() or all and RG.inst then state().left = "menu" end end
-- (dungeon mode for the one you stand in: it leads again)
function RG.Chosen(area)
  if RG.inst and area and D.INSTANCE_AREA[RG.inst] == area then state().left = nil; again() end
end
-- the dungeon's map: EverArrow's
function RG.Map()
  local e = ea()
  local DM = e and e.DungeonMap
  if DM and type(DM.Show) == "function" then return (pcall(DM.Show)) end
  return false
end
-- ------------------------------------------------------------------ EverArrow's map and arrow (user 2026-12-23: "Dungeon steps should interact with
-- the everarrow dungeon maps when possible, to further assist users")
local function same(a, b) return a and b and a.x and b.x and math.abs(a.x - b.x) < 3 and math.abs(a.y - b.y) < 3 end
-- where the arrow leads by hand (picked here or on EverArrow's map): { kind, name, x, y, title }
function RG.Picked()
  local e = ea()
  local ok, p = pcall(function() return e.Dungeon.Picked() end)
  return ok and type(p) == "table" and p or nil
end
-- can the arrow be sent to a spot by hand?
function RG.CanPick() local e = ea(); return RG.inst ~= nil and e ~= nil and type(e.Dungeon.Pick) == "function" and type(e.Dungeon.Picked) == "function" end
function RG.IsPicked(p) local k = RG.Picked(); return k ~= nil and (p.name ~= nil and k.name == p.name or same(k, p)) end
-- the arrow to a boss / a step / a spot; there already: back to the run's order. p = { name or stop, x, y, key, title }
function RG.PickSpot(p)
  if not (RG.CanPick() and p) then return false end
  local DG = ea().Dungeon
  local ok
  if RG.IsPicked(p) then ok = pcall(DG.Pick, nil)
  elseif not p.x then return false
  elseif p.name then ok = pcall(DG.Pick, { kind = "boss", name = p.name, x = p.x, y = p.y, title = p.title or p.name })
  else ok = pcall(DG.Pick, { kind = "stop", stop = p.stop, key = p.key, x = p.x, y = p.y, title = p.title }) end
  local DM = ea().DungeonMap
  if DM and DM.Draw then pcall(DM.Draw) end
  return ok
end
function RG.PickOfStep(s)
  local b = s and s.stop
  if not b then return nil end
  if b.kind == "boss" then return { name = b.name, x = b.x, y = b.y, title = s.task.short } end
  return b.x and { stop = b.kind, key = b.key, x = b.x, y = b.y, title = s.task.short } or nil
end
-- is EverArrow's dungeon map open?
function RG.MapOpen()
  local e = ea()
  local ok, f = pcall(function() return e.DungeonMap.Frame() end)
  return ok and type(f) == "table" and f.IsVisible and f:IsVisible() and true or false
end
-- the map with a boss (or a spot) in its middle, his window on it; quiet = only if it's open anyway
function RG.MapAt(p, quiet)
  local e = ea()
  local DM = e and e.DungeonMap
  if not DM or quiet and not RG.MapOpen() then return false end
  if type(DM.Focus) == "function" then return (pcall(DM.Focus, { name = p.name, x = p.x, y = p.y, title = p.title })) end
  if not quiet and not RG.Map() then return false end
  -- (no Focus in this EverArrow: what a click in its own list of bosses does)
  return (pcall(function()
    local V = DM.Main()
    if not (V and p.x) then return end
    V.follow, V.cx, V.cy = false, p.x, p.y
    V.s = min(V.s or 1, 1)
    DM.Draw()
    if not p.name then return end
    for _, list in ipairs({ e.Dungeon.Bosses and e.Dungeon.Bosses() or {}, e.Dungeon.Rares and e.Dungeon.Rares() or {} }) do
      for _, b in ipairs(list) do if b.name == p.name then DM.ShowBoss(b, 0, 0, V); return end end
    end
  end))
end
-- led to a thing a boss needs: a stop of the run (numbered on the map) until you have it
function RG.Fetch(need)
  local src = RG.Source(need)
  if not (src and src.x) then return false end
  local item = type(need.item) == "table" and need.item[1] or need.item
  -- (led there already: not any more)
  if not src.boss and (RG.IsPicked(src) or state().get and state().get[item]) then
    if RG.IsPicked(src) then RG.PickSpot(src) end
    if state().get then state().get[item] = nil end
    if RG.On() then again() end
    return true
  end
  if src.boss then return RG.PickSpot({ name = src.boss, x = src.x, y = src.y }) end
  local n = state()
  n.get = n.get or {}
  n.get[item] = src.key
  n.ev["get:" .. item] = nil
  if not RG.On() then return RG.PickSpot({ stop = "event", key = src.key, x = src.x, y = src.y, title = src.name }) end
  again()
  if not RG.IsPicked(src) then RG.PickSpot({ stop = "event", key = src.key, x = src.x, y = src.y, title = L("Get %s", D:Name("i" .. item)) }) end
  return true
end

-- ------------------------------------------------------------------ the bosses for the boss window
-- { list = { { b = stop, name, state, chk, t }, ... }, seq, part, dead, all, next = entry }: in walking order. state: "dead" / "next" / "todo" /
-- "skipped" (left out, or passed by) / "off" (nothing for you on him) / "missing" (his condition isn't met)
function RG.Board()
  if not (RG.inst and Q.char and D:Ready()) then return nil end
  local seq, way, part, _, dead, all = RG.Left()
  local notes, a = state(), (area())
  local at, far, nxt = {}, 0, nil
  for i, s in ipairs(seq) do if s.kind == "boss" then at[s] = i; nxt = nxt or s end end
  for _, b in ipairs(part.stops) do if b.kind == "boss" and b.dead and not b.spec.rare and not b.spec.free then far = max(far, b.order) end end
  local out = { list = {}, seq = seq, way = way, part = part, dead = dead, all = all, ask = RG.Asking() }
  for _, b in ipairs(part.stops) do
    if b.kind == "boss" then
      local chk = RG.Check(b.spec)
      local st
      if b.dead then st = "dead"
      elseif chk.state == "no" or b.spec.rare and b.order < far then st = nil
      elseif chk.state == "missing" then st = "missing"
      elseif notes.skip[b.id] then st = "skipped"
      elseif b == nxt then st = "next"
      elseif not at[b] then st = "off"
      elseif b.order < far and not b.spec.free then st = "skipped"
      else st = "todo" end
      if st then
        local e = { b = b, name = bossName(b), state = st, chk = chk, t = b.dead and a and Q.Bosses and Q.Bosses:KillTime(a, b.name) or nil }
        if b.spec.fights then e.name = L[b.name] end
        out.list[#out.list + 1] = e
        if st == "next" then out.next = e end
      end
    end
  end
  return out
end
RG.Worth = worth
RG.Room = room
RG.DungeonName = function() return dungeonName() end
RG.Reals = reals

function RG.MenuItems(s, add)
  local stop = s.stop
  if stop.kind == "event" then add(L["Done"], L["This is done: go on with the next step"], function() RG.Next(s) end)
  elseif stop.kind ~= "leave" and stop.kind ~= "ask" then add(L["Skip"], L["Leave it out of this run"], function() RG.Next(s) end) end
  add(L["Dungeon map"], L["EverArrow's map of this dungeon: the way, bosses, stairs and quest spots"], function() RG.Map() end)
  local l = parts()
  local _, now = RG.Part()
  for i, p in ipairs(l) do
    if (i ~= now or stop.kind == "ask") and p.title then add(L("Go to: %s", L[p.title]), L["Leads through this part of the dungeon instead"], function() RG.SetPart(i) end) end
  end
  local lib = Q.Library and Q.Library.Choice()
  local function whole(on) return function() Q.Library.Whole(on); lastFirst = nil; again() end end
  if lib == "lib" then add(L["Do the bosses as well"], L["The whole wing, not only what the library needs"], whole(true))
  elseif lib == "all" then add(L["Only the library"], L["Past the bosses, straight to the library"], whole(false)) end
  if lib == "lib" then      -- (which bosses: no question now)
  elseif RG.Every(l[now]) then
    add(L["Only what I need"], L["Only bosses with a quest, an upgrade or a Real for you"], function() RG.SetEvery(false) end)
  else
    add(L["Every boss"], L["The whole dungeon, boss after boss"], function() RG.SetEvery(true) end)
  end
  local n = state()
  if next(n.skip) or next(n.ev) or n.get and next(n.get) then add(L["Bring back what I skipped"], L["Everything you skipped or pressed Done on in this run"], RG.BringBack) end
  add(L["Leave the run guide"], L["Back to your normal route. It's back in your next run, or with /qc run."], RG.Leave)
end

-- ------------------------------------------------------------------ when to look again
local function replan() if RG.On() then soon() end end
local lookedAt                  -- (RG.inst is nil from the loading screen on: where this looked last)
local function look()
  local inst = whereInst()
  -- (out again: the run's steps are still the route)
  if inst ~= RG.inst or inst ~= lookedAt or not inst and P.runSteps and P.steps == P.runSteps then
    RG.inst, lookedAt = inst, inst
    RG.tries, lastFirst, questMemo = 0, nil, nil
    wipe(RG.mates); toldSig = nil
    -- (who has what the bosses in here need)
    if inst and RG.PLAN[inst] then Q.After(4, function()
      if RG.inst == inst and tell(true) then askOthers() end
    end) end
    wipe(spotCache); wipe(partCache); wipe(worthCache); wipe(queue); wipe(asked); wipe(lens)
    worker = nil
    if not (Q.char and Q.char.surveyDone) then return end
    if inst and D:Ready() then
      local old, notes = Q.char.runNotes, state()
      if old ~= notes then
        -- (a run of its own: what EverArrow still has as dead from the last one doesn't count - unless Runs has it too)
        if RG.walkedIn then
          for _, p in ipairs(parts()) do for _, b in ipairs(p.stops) do if b.kind == "boss" and killed(b.name) and not notes.seen[b.name] then notes.old[b.name] = true end end end
        end
      elseif RG.walkedIn then
        -- (walked in again - another wing, or back from the graveyard: from this door on)
        local was = notes.door and notes.door.n
        notes.door, notes.at = nil, nil
        -- (the menu was up when you left: walked in again, it leads again)
        if notes.left == "menu" then notes.left = nil end
        local _, n = door()
        if was and n ~= was then notes.part, notes.last = nil, nil end
      end
    end
    if inst and D:Ready() and Q.Library then Q.Library.Enter() end
    Q.Guide.focus = 1
    if inst then soon(0.1) else P:BuildAsync() end
    Q.After(0.5, function()
      RG.SharePart()
      if Q.RunWindow then Q.RunWindow.Enter(RG.inst); Q.RunWindow.AskAgain() end
      Q.Guide:Refresh()
    end)
  end
  RG.walkedIn = nil
end
RG.Look = look
-- (EverArrow places you a second after the loading screen: the first order starts from there)
Q:On("PLAYER_ENTERING_WORLD", function(isLogin, isReload)
  if not isLogin and not isReload then RG.walkedIn = true end
  -- (one dungeon straight into another copy of it, or a corpse run: looked at like coming in)
  RG.inst = nil
  Q.After(1.5, look)
end)
Q:On("ZONE_CHANGED_NEW_AREA", function() Q.After(1.6, look) end)
-- (the library run: EverArrow knows the room you came into - past the ledge)
for _, ev in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS" }) do Q:On(ev, function() if RG.inst == 429 then Q.After(1, replan) end end) end
Q:On("QC_READY", function() RG.inst = nil; Q.After(1.5, look) end)
-- (Runs says so on every coin and every bit of XP: only a kill, a tick taken off or another run matters here)
local runSig
Q:On("QC_RUN_CHANGED", function()
  if not RG.On() then return end
  local cur, n = Q.Runs:Current(), 0
  for _ in pairs(cur and cur.kills or {}) do n = n + 1 end
  local sig = (cur and cur.start or 0) .. ":" .. n
  if sig ~= runSig then runSig = sig; soon() end
end)
Q:On("QC_QUESTS_CHANGED", function() wipe(RG.retried); questMemo = nil; replan() end)
Q:On("QC_PREFS_CHANGED", function() wipe(worthCache); replan() end)
Q:On("PLAYER_EQUIPMENT_CHANGED", function() wipe(worthCache); RG.tries = 0; replan() end)
Q:On("PLAYER_REGEN_ENABLED", function()
  if not RG.inst then return end
  kick()
  Q.After(1, function() if RG.inst and D:Ready() and Q.char then tell(); if askLater then askOthers() end end end)
end)
-- (something a boss needs came into your bags, or left them; a member joined or left)
local needSig
Q:On("BAG_UPDATE_DELAYED", function()
  if not (RG.inst and D:Ready() and RG.PLAN[RG.inst]) then return end
  Q.Throttle("runneeds", 1, function()
    if not (RG.inst and Q.char and D:Ready()) then return end
    local t = { RG.inst, RG.inst == 429 and Q.Library and Q.Library.Key() or "" }
    for item in pairs(state().get or {}) do t[#t + 1] = item .. "=" .. P.ItemCount(item) end
    for _, b in ipairs((RG.Part()).stops) do if b.spec.need then t[#t + 1] = b.name .. RG.Check(b.spec).state end end
    local sig = table.concat(t, ",")
    if sig ~= needSig then needSig = sig; replan(); if Q.RunWindow then Q.RunWindow.Soon() end end
    tell()
  end)
end)
Q:On("GROUP_ROSTER_UPDATE", function() if RG.inst then Q.Throttle("runroster", 1, function() replan(); if Q.RunWindow then Q.RunWindow.Soon() end end) end end)
-- a boss is fought or dead, and only one part has him: that's where you are, whatever was answered (a dungeon that asks)
function RG.Fought(name)
  local i = asks() and partOf(name)
  local n = i and state()
  if not n or n.part == i then return end
  n.part = i
  if Q.RunWindow then Q.RunWindow.Ask(); Q.RunWindow.Soon(0.05) end
  soon()
end
local function boss(name)
  -- (noted with the guide off too: the next run is told by it)
  if not (RG.inst and Q.char and Q.char.runNotes and D:Ready()) then return end
  if not Q.Secret(name) and type(name) == "string" then
    -- (his name in the player's language: matched to the one the parts use)
    for _, p in ipairs(parts()) do
      for _, b in ipairs(p.stops) do
        if b.kind == "boss" and (b.name == name or b.spec.enc == name or b.nid and D:LocalName("c" .. b.nid) == name) then
          local n = state()
          n.last, n.old[b.name], n.seen[b.name] = b.name, nil, now()
        end
      end
    end
    RG.Fought(name)
  end
  replan()
end
-- a boss that is dead is fought again: this is the next run (only the group's leader sees the reset message, and the copy number
-- is mostly hidden). Not one you ticked off by hand, nor one who gets up again in his own fight (Mograine)
RG.AGAIN = 180
Q:On("ENCOUNTER_START", function(id, name)
  if not (RG.inst and Q.char and Q.char.runNotes and D:Ready() and Q.Runs) then return end
  if Q.Secret(name) or type(name) ~= "string" then
    local e = ea()
    name = e and e.Dungeon.EncounterName and not Q.Secret(id) and id and e.Dungeon.EncounterName(id) or nil
  end
  if type(name) ~= "string" then return end
  local n, cur = state(), Q.Runs:Current()
  for _, p in ipairs(parts()) do
    for _, b in ipairs(p.stops) do
      -- (he's here: what calls him is done)
      if b.kind == "boss" and b.spec.step and not n.ev["call:" .. b.name] and (b.name == name or b.spec.enc == name or b.nid and D:LocalName("c" .. b.nid) == name) then
        n.ev["call:" .. b.name] = true
        soon()
      end
      if b.kind == "boss" and (b.name == name or b.spec.enc == name or b.nid and D:LocalName("c" .. b.nid) == name) and killed(b.name, b.spec.enc) then
        local k = cur and cur.kills[b.name:lower()]
        if not (k and k.how == "hand") and n.seen[b.name] and now() - n.seen[b.name] > RG.AGAIN then Q.Runs:NewRun(); RG.Fought(name); return end
      end
    end
  end
  RG.Fought(name)
end)
Q:On("BOSS_KILL", function(_, name) boss(name) end)
Q:On("ENCOUNTER_END", function(_, name, _, _, ok) if not Q.Secret(ok) and (ok == 1 or ok == true) then boss(name) end end)
-- someone you had to talk to: once it's his turn (the Disciple stands at the door: a word on the way in doesn't count, he goes
-- when the bosses before him are dead)
local function talked()
  if not RG.On() then return end
  local kind, id = Q.ParseGUID(Q.UnitGUID("npc"))
  if kind ~= "Creature" or not id then return end
  for i, s in ipairs(P.steps or {}) do
    local b = s.run and s.stop
    if b and b.kind == "event" and b.spec.talk == id then
      local his = i == 1
      if b.spec.after then
        his = true
        for _, o in ipairs(RG.Part().stops) do if o.kind == "boss" and o.order < b.order and not o.spec.free and not killed(o.name) and not state().skip[o.id] then his = false end end
      end
      if his then RG.Next(s) end
      return
    end
  end
end
for _, ev in ipairs({ "GOSSIP_SHOW", "QUEST_GREETING", "QUEST_DETAIL" }) do Q:On(ev, talked) end

Q:Command("run", "step by step through the dungeon you're in: on / off", function()
  local n = Q.char.runNotes
  if Q.prefs.runGuide == false then Q.prefs.runGuide = nil; if n then n.left = nil end
  elseif RG.inst and n and n.inst == RG.inst and n.left then n.left = nil
  else Q.prefs.runGuide = false end
  Q:Print(Q.prefs.runGuide == false and L["Run guide off: a dungeon is one step of the route."] or L["Run guide on: inside a dungeon Questicus and EverArrow lead you step by step."])
  Q.Guide.focus = 1
  P:Reset()
  P:BuildAsync()
end)
