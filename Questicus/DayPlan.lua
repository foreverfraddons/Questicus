-- Economics > Save for something: the plan for today (design SavePlan, user 2026-12-30: "it needs a planner on the right that provide estimates based on
-- tasks you setup from the list of things to do to make gold ... setup a plan for the day that ever arrow can guide them through, estimate on how much in
-- how much time, and how long to reach goal at that rate"; "I love that design ... build that").
-- What there is to do and what it brings, the day put together from it with the ways between, when the goal is reached at that rate, and the
-- run through it: stop by stop with the arrow, the gold counted as it comes in (Ledger.lua). The page: HubGold.lua; between two stops a small window asks.
local Q = Questicus
local L = Q.L
local D = Q.Data
local GR, NW, PG, DK, LE, P = Q.Grind, Q.Feeds, Q.ProfGuide, Q.Desk, Q.Ledger, Q.Planner
local E = NW.Eco
local DP = {}
Q.DayPlan = DP
local floor, ceil, max, min, abs = math.floor, math.ceil, math.max, math.min, math.abs
DP.MOST, DP.STEP = 12, 900                     -- stops in a day; a farm's time goes in quarters of an hour
DP.WEEK = { 2, 3, 5, 7 }
local SOURCE = "Questicus day"
local MODES = { "dmode", "dwing", "emode", "xmode", "farm", "paused", "gmode" }
local function clock() return GetServerTime and GetServerTime() or time and time() or 0 end
local function num(v) if v == nil or Q.Secret(v) then return nil end return tonumber(v) end
local function changed() Q:Send("QC_DAYPLAN") end

-- ------------------------------------------------------------------ what is kept, for this character
-- Q.char.save.day = { budget = seconds, week = days, list = { { key, len = seconds of farming or nil, save = the task as it was (Small) }, ... }, run = nil or { at, sub, t =
-- begun, last = seen last, secs = seconds there, there, coin = { coins, quest gold, day } when you got there, loot = { [item] = how many you found at this stop }, all = the same for the
-- whole day, px = { [item] = worth of one when found first }, stops = the plan as it was, got = { copper a stop }, spent = { seconds a stop }, mode = { i, x, y } the place
-- grind mode was started for, was = the modes that were on before } }; Q.char.save.real = { [key] = { copper, seconds } }
local function n0(v) return type(v) == "number" and v or 0 end
local function place(s)
  if type(s) ~= "table" or type(s.i) ~= "number" or type(s.x) ~= "number" or type(s.y) ~= "number" or type(s.stops) ~= "table" or type(s.mobs) ~= "table" or not s.stops[1] then return nil end
  for _, v in ipairs(s.stops) do if type(v) ~= "table" or type(v.x) ~= "number" or type(v.y) ~= "number" then return nil end end
  for _, v in ipairs(s.mobs) do if type(v) ~= "table" or type(v[1]) ~= "number" then return nil end end
  return s
end
function DP.Cfg()
  local c = Q.char
  if type(c.save) ~= "table" then c.save = {} end
  local s = c.save
  if type(s.day) ~= "table" then s.day = {} end
  local d = s.day
  d.budget = max(3600, min(8 * 3600, tonumber(d.budget) or 2 * 3600))
  d.week = max(1, min(7, tonumber(d.week) or 5))
  if type(d.list) ~= "table" then d.list = {} end
  for i = #d.list, 1, -1 do
    local e = d.list[i]
    if type(e) ~= "table" or type(e.key) ~= "string" then table.remove(d.list, i) else e.len = tonumber(e.len) and max(DP.STEP, min(8 * 3600, tonumber(e.len))) or nil end
  end
  local r = d.run
  if r ~= nil and (type(r) ~= "table" or type(r.stops) ~= "table" or #r.stops == 0 or type(r.at) ~= "number" or r.at < 1 or type(r.got) ~= "table" or type(r.spent) ~= "table") then d.run = nil
  elseif r then
    for _, k in ipairs({ "loot", "all", "px", "coin" }) do if type(r[k]) ~= "table" then r[k] = {} end end
    for _, k in ipairs({ "loot", "all", "px" }) do for id, v in pairs(r[k]) do if type(v) ~= "number" then r[k][id] = nil end end end
    r.secs, r.sub, r.mailed, r.casts = n0(r.secs), max(1, n0(r.sub)), n0(r.mailed), n0(r.casts)
    for _, x in ipairs(r.stops) do
      if type(x) ~= "table" or type(x.key) ~= "string" or type(x.title) ~= "string" or type(x.gold) ~= "number" or type(x.n) ~= "number" or x.n < 1 then d.run = nil break end
      if type(x.steps) ~= "table" then x.steps = {} end
      if type(x.p) ~= "table" or type(x.p.x) ~= "number" or type(x.p.y) ~= "number" then x.p = nil end
      if type(x.ids) ~= "table" then x.ids = nil end
      if x.well ~= nil and (type(x.well) ~= "table" or type(x.well.i) ~= "number" or type(x.well.x) ~= "number" or type(x.well.y) ~= "number" or type(x.item) ~= "number" or type(x.spell) ~= "number") then x.well = nil end
      x.place = place(x.place)
    end
  end
  return d
end
local function real() local s = Q.char.save; if type(s.real) ~= "table" then s.real = {} end return s.real end
-- what a place really gave you an hour, once you were at it for ten minutes in all
function DP.Real(key)
  DP.Cfg()
  local r = real()[key]
  if type(r) ~= "table" or (tonumber(r[2]) or 0) < 600 then return nil end
  return max(0, tonumber(r[1]) or 0) / r[2] * 3600
end

-- ------------------------------------------------------------------ what there is to do
local cache = {}
local function kept(key, sec, fn)
  local e, now = cache[key], GetTime and GetTime() or 0
  if e and now - e[1] < sec and now >= e[1] then return e[2] end
  local v = fn()
  cache[key] = { now, v }
  return v
end
function DP.Forget() cache = {} end
for _, e in ipairs({ "BAG_UPDATE_DELAYED", "QC_QUESTS_CHANGED", "QC_GRIND_LIST", "TRADE_SKILL_LIST_UPDATE", "AUCTION_HOUSE_CLOSED", "PLAYER_LEVEL_UP" }) do Q:On(e, function() cache = {} end) end
-- seconds from one spot to another; nil: not known
local function way(from, to)
  if not from or not to then return nil end
  local ok, p, t = pcall(P.NearestPoint, { to }, nil, from)
  return ok and p and num(t) or nil
end
-- needs others: a dungeon or raid quest, or one the game calls a group quest
function DP.Together(id, info)
  if info and info.elite and (info.level or 1) > (Q.player.level or 1) - 5 then return true end
  local ok, tag = pcall(C_QuestLog and C_QuestLog.GetQuestTagInfo or function() end, id)
  local t = ok and type(tag) == "table" and num(tag.tagID)
  return t == 1 or t == 81 or t == 62 or t == 88 or t == 89
end
-- the quests in your log that pay gold: { id, copper, complete, p = where they are handed in }
local function paying()
  return kept("paying", 10, function()
    local out = {}
    for id, e in pairs(Q.Quests.log or {}) do
      local info = Q.Quests:Info(id)
      local m = info and not (type(e) == "table" and e.failed) and Q.Quests.RewardMoney(id) or 0
      -- (not finished, and nothing you do alone on the way: a dungeon's, a group's)
      if m > 0 and not (type(e) == "table" and e.complete == true) and DP.Together(id, info) then m = 0 end
      if m > 0 then
        local p
        for _, k in ipairs(info.enders or {}) do for _, x in ipairs(D:Points(k) or {}) do if not p and x.i and x.x then p = x end end end
        out[#out + 1] = { id = id, m = m, done = type(e) == "table" and e.complete == true, p = p }
      end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
  end)
end
-- from one to the next of them, always the nearest; seconds, and where it starts
local function round(l, from)
  local left, t, at, first = {}, 0, from, nil
  for _, q in ipairs(l) do if q.p then left[#left + 1] = q end end
  local n = 0
  while #left > 0 and n < 15 do
    local bi, bd
    for i, q in ipairs(left) do
      local d = at and at.i == q.p.i and math.sqrt((at.x - q.p.x) ^ 2 + (at.y - q.p.y) ^ 2) or 1e9
      if not bd or d < bd then bi, bd = i, d end
    end
    local q = table.remove(left, bi)
    if first then t = t + min(1200, way(at, q.p) or 300) else first = q.p end
    at, n = q.p, n + 1
  end
  return t + #left * 120, first
end
local function questTask(key, l, title, sub)
  if #l == 0 then return nil end
  local gold, work, ids = 0, 0, {}
  for i, q in ipairs(l) do
    gold = gold + q.m; ids[i] = q.id
    if not q.done then
      local info = Q.Quests:Info(q.id)
      local ok, m = pcall(P.Meta, q.id)
      local ok2, w = pcall(P.WorkTime, q.id, ok and type(m) == "table" and m or { info = info })
      work = work + (ok2 and num(w) or 420)
    else work = work + 20 end
  end
  local walk, p = round(l, D:PlayerPos())
  return { key = key, cat = "quest", icon = "Interface\\GossipFrame\\AvailableQuestIcon", quest = true, title = title, sub = sub, once = true, gold = gold, t = max(60, work + walk), p = p, ids = ids, from = "quest",
    steps = { L["Follow your route"], #l == 1 and L["Hand in 1 quest"] or L("Hand in %d quests", #l) } }
end
-- your own last days: what quests, loot and vendors gave you an hour
local function ownRate()
  return kept("own", 60, function()
    local e = LE.Me()
    if not e then return { 0, 0 } end
    local sum, sec, quest = 0, 0, 0
    for i = 0, 6 do
      local d = e.days[LE.Day(clock() - i * 86400)]
      if type(d) == "table" and type(d.i) == "table" then
        quest = quest + (tonumber(d.i.quest) or 0)
        sum = sum + (tonumber(d.i.coin) or 0) + (tonumber(d.i.vendor) or 0)
        sec = sec + (tonumber(d.p) or 0)
      end
    end
    if sec < 7200 then return { 0, 0 } end
    return { (sum + quest) / sec * 3600, sum / sec * 3600 }
  end)
end
-- made once in some days
local SLOW = { [14342] = 4, [15407] = 3, [12360] = 2 }
-- those of them with a cooldown of their own (Cured Rugged Hide waits for its salt)
local WEEK = 8 * 86400 -- (an end further ahead than that is a damaged one)
local COOL = { [14342] = 4, [12360] = 2 }
-- What you can't make again yet (user 2026-12-30: "if I'm on cooldown it shouldn't be an option to add to my planner"). The game tells a recipe's cooldown only once your own
-- window of that profession was open, and forgets it at the next login: so when it ends is written down. Q.char.craftcd[spell] = when it is ready again (server time), 0 = it was
-- ready when last seen
local function cds() if type(Q.char.craftcd) ~= "table" then Q.char.craftcd = {} end return Q.char.craftcd end
-- (the ends that are only reckoned, from making the thing: the window may correct those)
local function guessed() if type(Q.char.craftcdg) ~= "table" then Q.char.craftcdg = {} end return Q.char.craftcdg end
-- the profession window: when it opened, nil = shut (from one profession to the next, the old one's "closed" may come after the new one's "open")
local shown
-- somebody else's window: a linked one, the guild's, an NPC's
local function others()
  local C = C_TradeSkillUI
  for _, f in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsTradeSkillGuildMember", "IsNPCCrafting" }) do
    if C and C[f] then
      local ok, v = pcall(C[f])
      if not ok or Q.Secret(v) or v then return true end
    end
  end
  return false
end
-- true: not ready; false: ready; nil: has a cooldown of days, and nobody has seen yet whether it is ready
local function cooling(spell, item)
  local C = C_TradeSkillUI
  if C and C.GetRecipeCooldown and not others() then
    local ok, left = pcall(C.GetRecipeCooldown, spell)
    if ok and (num(left) or 0) > 0 then return true end
  end
  local ends = tonumber(cds()[spell])
  if ends then return ends > clock() and ends < clock() + WEEK end
  if COOL[item] then return nil end
  return false
end
DP.Cooling = cooling
-- true: something new (it runs down all the time: a minute more or less is the same end)
local function setCd(spell, ends, guess)
  local t = cds()
  local was = tonumber(t[spell])
  guessed()[spell] = guess
  if was and (was == ends or was > 0 and ends > 0 and abs(was - ends) < 90) then return false end
  t[spell] = ends
  return true
end
-- off the plan with what can't be made; not during a run
local function prune()
  local d = DP.Cfg()
  if d.run then return end
  for i = #d.list, 1, -1 do
    local e = d.list[i]
    local spell = tonumber(e.key:match("^c(%d+)$"))
    if spell and cooling(spell) then
      table.remove(d.list, i)
      Q:Print(L("%s can't be made again yet: it is off your plan for today.", type(e.save) == "table" and type(e.save.title) == "string" and e.save.title or "?"))
    end
  end
end
-- your own profession window is open: it knows the cooldowns of all its recipes. "None" is only believed when the window has been open for three seconds (its data comes
-- bit by bit), not in the minute after you made the thing, and never against an end the window itself told that is still ahead
local made = {}
function DP.Cooldowns()
  local C = C_TradeSkillUI
  if not (C and C.GetAllRecipeIDs and C.GetRecipeCooldown and Q.char and D:Ready()) then return end
  local t = GetTime and GetTime() or 0
  if not shown then
    local f = _G.ProfessionsFrame
    if not (f and f.IsShown and f:IsShown() == true) then return end
    shown = t
  end
  if others() then return end
  local ok, ids = pcall(C.GetAllRecipeIDs)
  local new = false
  for _, id in ipairs(ok and type(ids) == "table" and ids or {}) do
    local rec = D.db.recipe and D.db.recipe[id]
    local ok2, left = pcall(C.GetRecipeCooldown, id)
    if rec and ok2 and not Q.Secret(left) then
      left = num(left) or 0
      local ends = tonumber(cds()[id])
      if left > 0 then new = setCd(id, clock() + left) or new
      elseif t - shown > 3 and t - (made[id] or -100) > 60 and (COOL[rec.m] or ends) and not (ends and ends > clock() and ends < clock() + WEEK and not guessed()[id]) then new = setCd(id, 0) or new end
    end
  end
  if new then DP.Forget(); prune(); changed() end
end
Q:On("TRADE_SKILL_LIST_UPDATE", function() Q.Throttle("craft-cd", 0.5, DP.Cooldowns) end)
Q:On("TRADE_SKILL_SHOW", function() shown = GetTime and GetTime() or 0; Q.After(1, DP.Cooldowns); Q.After(3.5, DP.Cooldowns) end)
Q:On("TRADE_SKILL_CLOSE", function() shown = nil end)
-- you made something: one with a cooldown isn't made again for days, also when the window is shut before it says so (and transmutes share theirs: all are read again)
function DP.Made(spell)
  local rec = Q.char and D:Ready() and D.db.recipe and D.db.recipe[spell]
  if not rec then return end
  if COOL[rec.m] then
    made[spell] = GetTime and GetTime() or 0
    setCd(spell, clock() + COOL[rec.m] * 86400, true)
    DP.Forget(); prune(); changed()
  end
  Q.Throttle("craft-cd2", 2, DP.Cooldowns)
end
-- crafts left out because nobody knows whether they are ready: { title, ... }
DP.unseen = {}
-- a craft worth selling: as many as the market takes (15 of 100 on sale) and your gold buys the materials for. The way to the auction house, buying what is missing and
-- putting them up are part of its time
local function craftTask(e)
  local cd = cooling(e.spell, e.item)
  if cd == nil then DP.unseen[#DP.unseen + 1] = { e.title, e.line } end
  if cd ~= false then return nil end
  local rec = D.db.recipe and D.db.recipe[e.spell]
  local d = Q.Market.by and Q.Market.by[e.item]
  local n = SLOW[e.item] and 1 or max(1, min(20, floor((d and d.a or 0) * 0.15 / max(1, e.yield or 1))))
  local purse, kinds, spend = DK.Purse(), 0, 0
  while n >= 1 do
    local cost = 0
    kinds = 0
    for it, q in pairs(rec and rec.re or {}) do
      local miss = max(0, q * n - DK.Have(it))
      if miss > 0 then kinds = kinds + 1; cost = cost + miss * (PG.Price(it) or 0) end
    end
    spend = cost
    if cost <= purse then break end
    n = n - 1
  end
  if n < 1 then return nil end
  local ah = DK.Nearest()
  -- (made at a moonwell: the way there from the auction house and back is part of its time; with everything in your bags you go straight to it)
  local kind, w, more = Q.Places.SPELL[e.spell], nil, 0
  if kind then
    local wp, _, t = Q.Places.Find(kind, ah and ah.p)
    if wp then w = { i = wp.i, x = wp.x, y = wp.y, kind = kind }; more = (ah and num(t) or 0) * (kinds > 0 and 2 or 1) end
  end
  local make = n > 1 and L("Make %d", n) or L["Make it"]
  if w then local z = Q.Places.Zone(w); make = L("Make it there: %s", L[Q.Places.NAMES[kind]] .. (z and ", " .. z or "")) end
  local what = e.title
  if n > 1 then what = n .. "x " .. what end
  return { key = "c" .. e.spell, cat = "craft", icon = e.icon, title = what, sub = e.sub2 or e.sub, once = true, gold = e.auction * n, t = 120 + n * 5 + kinds * 45 + 60 + more, p = w and kinds == 0 and w or ah and ah.p, well = w, last = w and ah and ah.p or nil, item = e.item, every = SLOW[e.item], spell = e.spell, n = n, spend = spend, mail = true, way = e,
    steps = { kinds > 0 and L["At the auction house: buy what your Workbench list says is missing"] or L["You have all the materials"], make, L["Sell it at the auction house"] } }
end
-- { key, cat = quest / farm / ah / craft, title, sub, icon / mob, once + gold + t (seconds), or rate (copper an hour), p = where, steps = words, every = days until it can be
-- done again, mine = the rate is your own }
function DP.Tasks()
  return kept("tasks", 10, function()
    local out = {}
    DP.unseen = {}
    local function add(t) if t then out[#out + 1] = t end end
    local ready, open = {}, {}
    for _, q in ipairs(paying()) do table.insert(q.done and ready or open, q) end
    add(questTask("ready", ready, L["Hand in finished quests"], #ready == 1 and L["1 is ready"] or L("%d are ready", #ready)))
    add(questTask("open", open, L["Quests with gold"], #open == 1 and L["1 in your log"] or L("%d in your log", #open)))
    local hourly, once = E.Ways()
    for _, e in ipairs(once) do
      if e.kind == "sell" then
        local n = #(NW.BagGain())
        local ah = DK.Nearest()
        add({ key = "bags", cat = "ah", icon = e.icon, title = e.title, sub = e.sub, once = true, gold = e.auction, t = 90 + min(20, n) * 20, p = ah and ah.p, mail = true, way = e,
          steps = { L["Go to the auction house"], L["Put them up: your list shows the prices"], L["The gold comes by mail when they sell"] } })
      elseif e.kind == "craft" and e.spell then add(craftTask(e)) end
    end
    for _, e in ipairs(hourly) do
      local got = DP.Real(e.key)
      local rate = got or e.coin + e.vendor + e.auction
      if e.place then
        local s = e.place
        add({ key = e.key, cat = "farm", mob = e.mob, title = e.title, sub = e.sub, rate = rate, mine = got ~= nil, p = { i = s.i, x = s.x, y = s.y }, place = s, way = e,
          steps = { L("Go to %s", GR.ZoneOf(s)), L["Kill and loot along the loop"], L["Sell what you found"] } })
      else
        local p = e.area and D:Entrance(e.area)[1]
        add({ key = e.key, cat = "farm", icon = e.icon, title = e.title, sub = e.report and L("Players report %s gold an hour", e.report) or e.sub, rate = rate, mine = got ~= nil, p = p, way = e,
          steps = { p and L["Go to the entrance"] or L["Read the post"], L["Run it: loot and coins are counted"], L["Sell what you found"] } })
      end
    end
    local lately = ownRate()
    local r = DP.Real("route") or lately[1]
    if r > 0 then
      add({ key = "route", cat = "quest", icon = "Interface\\Icons\\INV_Misc_Map_01", title = L["Go on with your route"], sub = L["What quests and loot gave you lately"], rate = r, mine = true, route = true, bare = lately[1] > 0 and r * lately[2] / lately[1] or r,
        steps = { L["Follow your route"], L["Every reward is counted"] } })
    end
    for _, t in ipairs(out) do t.hour = t.rate or t.gold / max(60, t.t) * 3600 end
    table.sort(out, function(a, b) if a.hour ~= b.hour then return a.hour > b.hour end return a.key < b.key end)
    return out
  end)
end
function DP.Task(key) for _, t in ipairs(DP.Tasks()) do if t.key == key then return t end end end
-- what is kept of a task with the plan: the search for places lists only the best near you, what you planned stays
local function small(k)
  local o = { title = k.title, sub = k.sub, cat = k.cat, mob = k.mob, icon = type(k.icon) == "string" and k.icon or nil, once = k.once, rate = k.rate, steps = k.steps, p = k.p and { i = k.p.i, x = k.p.x, y = k.p.y }, well = k.well and { i = k.well.i, x = k.well.x, y = k.well.y, kind = k.well.kind } }
  local s = k.place
  if s then
    o.place = { i = s.i, x = s.x, y = s.y, lo = s.lo, hi = s.hi, xph = s.xph, cph = s.cph, n = s.n, len = s.len, stops = {}, mobs = {} }
    for i, v in ipairs(s.stops or {}) do o.place.stops[i] = { x = v.x, y = v.y, n = v.n } end
    for i, v in ipairs(s.mobs or {}) do o.place.mobs[i] = { v[1], v[2] } end
  end
  return o
end
-- the task of a line of your plan; gone = there is nothing left to do for it
local function taskOf(e)
  local k = DP.Task(e.key)
  if k then return k end
  local s = type(e.save) == "table" and type(e.save.title) == "string" and e.save
  local o = { key = e.key, title = s and s.title or e.key, sub = "", steps = {}, cat = s and s.cat or "farm", mob = s and num(s.mob), icon = s and s.icon, once = true, gold = 0, t = 0 }
  if s and not s.once and type(s.rate) == "number" and type(s.p) == "table" and type(s.p.x) == "number" and type(s.p.y) == "number" then
    o.once, o.gold, o.t, o.rate = nil, nil, nil, DP.Real(e.key) or s.rate
    o.sub, o.p, o.steps = s.sub or "", s.p, type(s.steps) == "table" and s.steps or {}
    o.place = place(s.place)
    return o
  end
  o.gone = true
  return o
end

-- ------------------------------------------------------------------ the day
-- the plan with its times: { rows = { { task, len, go = seconds to get there, n = seconds of it, gold, from }, ... }, t, gold, hour = copper a second of farming with its ways, every = copper a day of what
-- comes again }. list: another one than yours
DP.UNKNOWN = 1200                              -- a way nobody knows: twenty minutes
function DP.Day(list)
  local at, t = D:PlayerPos(), 0
  -- (gold: what is in your hands today; mail: what comes later, when it sells)
  local o = { rows = {}, gold = 0, mail = 0, every = 0, farm = 0, farmT = 0 }
  list = list or DP.Cfg().list
  local quests = false
  for _, e in ipairs(list) do if e.key == "ready" or e.key == "open" then quests = true end end
  for i, e in ipairs(list) do
    local k = taskOf(e)
    local go, lost = 0, nil
    if k.p then
      local w = false
      if at then w = kept(("w%s:%d:%d:%s"):format(tostring(at.i), floor((at.x or 0) / 60), floor((at.y or 0) / 60), k.key), 60, function() return way(at, k.p) or false end) end
      if w then go = w else go, lost = DP.UNKNOWN, true end
    end
    local n = k.once and k.t or e.len or 3600
    -- (your route's own gold without the quests that are a stop of their own)
    local g = k.once and k.gold or (k.route and quests and k.bare or k.rate) * n / 3600
    o.rows[#o.rows + 1] = { task = k, i = i, len = n, go = go, lost = lost, n = n, gold = g, from = t }
    t = t + go + n
    if k.mail then o.mail = o.mail + g else o.gold = o.gold + g end
    if not k.once then o.farm, o.farmT = o.farm + g, o.farmT + go + n end
    if k.every then o.every = o.every + g / k.every end
    at = k.last or k.p or at
  end
  o.t = t
  return o
end
-- days like this one until `left` copper are there, with so many seconds a day. What comes only once counts only today
function DP.Days(day, left, sec)
  if left <= 0 then return 0 end
  local r = (day.farmT > 0 and day.farm / day.farmT * sec or 0) + day.every
  if r <= 0 then return nil end
  return ceil(left / r)
end
-- the date that is, when you play so many days a week
function DP.Date(days) return clock() + ceil(days * 7 / DP.Cfg().week) * 86400 end

function DP.Has(key) for i, e in ipairs(DP.Cfg().list) do if e.key == key then return i end end end
function DP.Toggle(key)
  local d = DP.Cfg()
  if d.run then return false end
  local i = DP.Has(key)
  if i then table.remove(d.list, i)
  else
    local k = DP.Task(key)
    if not k or #d.list >= DP.MOST then return false end
    local e = { key = key, save = small(k) }
    if not k.once then
      -- (the time still free, the way there taken off)
      local free = d.budget - DP.Day().t
      d.list[#d.list + 1] = e
      e.len = DP.STEP
      local go = DP.Day().rows
      free = free - (go[#go] and go[#go].go or 0)
      e.len = max(2 * DP.STEP, floor(free / DP.STEP) * DP.STEP)
    else d.list[#d.list + 1] = e end
  end
  changed()
  return true
end
function DP.Len(i, by)
  local d = DP.Cfg()
  local e = d.list[i]
  if d.run or not e then return end
  e.len = max(DP.STEP, min(8 * 3600, (e.len or 3600) + by))
  changed()
end
function DP.Move(i, by)
  local d = DP.Cfg()
  local j = i + by
  if d.run or not d.list[i] or not d.list[j] then return end
  d.list[i], d.list[j] = d.list[j], d.list[i]
  changed()
end
function DP.Budget(sec) DP.Cfg().budget = max(3600, min(8 * 3600, sec)); changed() end
-- fills your time: what comes at once and pays best for its time first, up to six tenths of it, then the best farm for the rest, in an order without detours
function DP.Fill()
  local d = DP.Cfg()
  if d.run then return end
  local list, farms, purse = {}, {}, DK.Purse()
  local function secs(l) return DP.Day(l).t end
  for _, k in ipairs(DP.Tasks()) do
    if not k.once then farms[#farms + 1] = k
    elseif k.gold > 0 and #list < DP.MOST - 1 and (k.spend or 0) <= purse then
      list[#list + 1] = { key = k.key, save = small(k) }
      if secs(list) > d.budget * 0.6 then table.remove(list) else purse = purse - (k.spend or 0) end
    end
  end
  -- the nearest one next
  local out, at = {}, D:PlayerPos()
  while #list > 0 do
    local bi, bd
    for i, e in ipairs(list) do
      local k = DP.Task(e.key)
      local t = k.p and at and (way(at, k.p) or DP.UNKNOWN) or 0
      if not bd or t < bd then bi, bd = i, t end
    end
    local e = table.remove(list, bi)
    out[#out + 1] = e
    local k = DP.Task(e.key)
    at = k.last or k.p or at
  end
  -- the farm that brings most in what is left of the time, its way there counted
  local free = d.budget - secs(out)
  local best, bl, bg = nil, 0, 0
  for _, k in ipairs(farms) do
    local go = k.p and (at and way(at, k.p) or DP.UNKNOWN) or 0
    local len = floor((free - go) / DP.STEP) * DP.STEP
    if len >= DP.STEP and k.rate * len > bg then best, bl, bg = k, len, k.rate * len end
  end
  if best then out[#out + 1] = { key = best.key, len = bl, save = small(best) } end
  d.list = out
  changed()
end

-- ------------------------------------------------------------------ through the day, with the arrow
local function ea() return Q.Arrow and Q.Arrow.EverArrow and Q.Arrow.EverArrow() end
local function unlead()
  local e = ea()
  local ok, tg = pcall(e and e.Targets or function() end, e)
  if e and ok and type(tg) == "table" and tg[SOURCE] then pcall(e.ClearTarget, e, SOURCE) end
end
local function lead(p, title, auto)
  local e = ea()
  if not e then Q:Print(L["EverArrow isn't loaded - Questicus needs it for the arrow (it comes with Questicus)."]) return false end
  unlead()
  local m, x, y = D:MapPos(p)
  if not m then return false end
  local ok, done = Q.Arrow.Trip(e, { source = SOURCE, map = m, x = x, y = y, title = title }, auto)
  return ok and done and true or false
end
-- What came in at a stop: the coins mobs and quests gave since you got there (Ledger.lua), and what you found, at the price it had when you found the first one. What
-- comes out of the bank, the mail, a trade, a shop or the auction house was not found; what you sell or put away stays found
local function income(since)
  local e = LE.Me()
  if not e then return 0, 0 end
  local s, q = 0, 0
  for day, d in pairs(e.days) do
    local t = type(day) == "string" and day >= since and type(d) == "table" and type(d.i) == "table" and d.i
    if t then s, q = s + (tonumber(t.coin) or 0), q + (tonumber(t.quest) or 0) end
  end
  return s, q
end
local open, shut = {}, -10
for kind, ev in pairs({ vendor = { "MERCHANT_SHOW", "MERCHANT_CLOSED" }, mail = { "MAIL_SHOW", "MAIL_CLOSED" }, trade = { "TRADE_SHOW", "TRADE_CLOSED" }, ah = { "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED" }, bank = { "BANKFRAME_OPENED", "BANKFRAME_CLOSED" },
  guild = { "GUILDBANKFRAME_OPENED", "GUILDBANKFRAME_CLOSED" }, quest = { "QUEST_COMPLETE", "QUEST_FINISHED" } }) do
  Q:On(ev[1], function() DP.Bags(); open[kind] = true end)
  Q:On(ev[2], function() DP.Bags(); open[kind] = nil; shut = GetTime and GetTime() or 0 end)
end
local function count() local o = {}; for _, b in ipairs(NW.Bags()) do o[b.id] = (o[b.id] or 0) + b.n end return o end
local function worth(id)
  local v = D.db.iprice and D.db.iprice[id] and tonumber(D.db.iprice[id][2]) or 0
  return max(v, (PG.Worth(id) or 0) * 0.95)
end
local last                                     -- what your bags held a moment ago
local settled = 0                              -- (a loading screen, a login: the bags fill up again piece by piece, and no window is open any more)
Q:On("PLAYER_LEAVING_WORLD", function() last = nil; settled = (GetTime and GetTime() or 0) + 60 end)
Q:On("PLAYER_ENTERING_WORLD", function() last = nil; for k in pairs(open) do open[k] = nil end; settled = (GetTime and GetTime() or 0) + 4; Q.After(4.1, function() DP.Bags() end) end)
-- the bags changed
function DP.Bags()
  local c = Q.char
  local r = c and type(c.save) == "table" and type(c.save.day) == "table" and type(c.save.day.run) == "table" and DP.Run()
  if not r or not r.there or not D:Ready() or (GetTime and GetTime() or 0) < settled then last = nil return end
  local cur = count()
  local free = next(open) == nil and (GetTime and GetTime() or 0) - shut > 1.5
  if last and free then
    for id, n in pairs(cur) do
      local by = n - (last[id] or 0)
      if by > 0 then
        r.px[id] = r.px[id] or worth(id)
        r.loot[id], r.all[id] = (r.loot[id] or 0) + by, (r.all[id] or 0) + by
      end
    end
    -- (used up or thrown away)
    for id, n in pairs(last) do
      local by = n - (cur[id] or 0)
      if by > 0 then for _, t in ipairs({ r.loot, r.all }) do if t[id] then t[id] = max(0, t[id] - by) end end end
    end
  end
  -- (still empty after a loading screen: not here yet, the next count is the start)
  if last == nil and next(cur) == nil and (GetTime and GetTime() or 0) - settled < 60 and settled > 0 then return end
  last = cur
end
Q:On("BAG_UPDATE_DELAYED", function() DP.Bags() end)
function DP.Run() return DP.Cfg().run end
-- this stop so far, in copper; nil: comes by mail, later
function DP.Got()
  local r = DP.Run()
  local x = r and r.stops[r.at]
  if not x or x.mail then return nil end
  if not r.there then return 0 end
  local b = r.coin
  local s, q = income(type(b[3]) == "string" and b[3] or LE.Day())
  s, q = max(0, s - (tonumber(b[1]) or s)), max(0, q - (tonumber(b[2]) or q))
  if x.from == "quest" then return q end
  if x.key ~= "route" then q = 0 end
  for id, n in pairs(r.loot) do s = s + n * (r.px[id] or 0) end
  return s + q
end
-- of what you found today, what still lies in your bags
local function inHand(r)
  local cur, s = nil, 0
  if next(r.all) then cur = count() end
  for id, n in pairs(r.all) do s = s + min(n, cur[id] or 0) * (r.px[id] or 0) end
  return s
end
local start, well
local function begin(i)
  local r = DP.Run()
  r.at, r.sub, r.secs, r.there, r.due, r.made, r.had, r.casts, r.loot, r.coin = i, 1, 0, nil, nil, nil, nil, 0, {}, {}
  last = nil
  start(true)
  changed()
end
function DP.Start()
  local d = DP.Cfg()
  local day = DP.Day()
  if d.run or #day.rows == 0 then return false end
  if P.Syncing and P.Syncing() then Q:Print(L["You follow your party leader's route - stop following first (/qc sync)."]) return false end
  local stops = {}
  for _, w in ipairs(day.rows) do
    local k = w.task
    if not k.gone then stops[#stops + 1] = { key = k.key, title = k.title, icon = k.icon, mob = k.mob, gold = w.gold, rate = k.rate, n = w.n, go = w.go, once = k.once, mail = k.mail, from = k.from, ids = k.ids, spell = k.spell, made = k.n, well = k.well and small(k).well, item = k.item, steps = k.steps, cat = k.cat, place = k.place and small(k).place, p = k.p and { i = k.p.i, x = k.p.x, y = k.p.y } } end
  end
  if #stops == 0 then return false end
  d.run = { at = 1, stops = stops, got = {}, spent = {}, loot = {}, all = {}, px = {}, coin = {}, mailed = 0, t = clock(), last = clock(), was = {} }
  begin(1)
  return true
end
-- nothing of ours leads any more. Grind mode only when it is still the place we started it for (r.mode: also after a relog)
local function quiet()
  unlead()
  local r = DP.Run()
  if DK.leg == "ah" and r and r.led then DK.Stop() end
  local g = GR.On()
  if g and r and type(r.mode) == "table" and g.i == r.mode[1] and g.cx == r.mode[2] and g.cy == r.mode[3] then GR.Stop(true, true); P:ModeChanged() end
  if r then r.led, r.mode = nil, nil end
end
-- something else leads you now, which the plan would end
function DP.Other() for _, k in ipairs(MODES) do if Q.char[k] then return true end end return false end
-- (what is on is remembered when the plan really ends it, not before)
local function hold()
  local r = DP.Run()
  if type(r.was) ~= "table" then r.was = {} end
  for _, k in ipairs(MODES) do if Q.char[k] and r.was[k] == nil then r.was[k] = Q.char[k] end end
end
local function route()
  hold()
  if GR.On() then GR.Stop(true, true) end
  for _, k in ipairs(MODES) do Q.char[k] = nil end
  P:ModeChanged()
end
-- the plan is over: what was on before it is on again, unless you picked something new
local function giveBack(r)
  if type(r.was) ~= "table" or next(r.was) == nil or DP.Other() then return end
  for _, k in ipairs(MODES) do Q.char[k] = r.was[k] end
  r.was = nil
  P:ModeChanged()
  Q:Send("QC_PREFS_CHANGED")
end
-- something made at a moonwell: to the auction house while materials are missing, to the well with all of them in your bags, back to the auction house with what you made
local function mats(x)
  local rec = D:Ready() and D.db.recipe and D.db.recipe[x.spell]
  if not rec then return false end
  for it, q in pairs(rec.re or {}) do if DK.Have(it) < q * (x.made or 1) then return false end end
  return true
end
function well(r, x, auto)
  if (r.sub or 1) < 3 then r.sub = mats(x) and 2 or 1 end
  r.lack = nil
  if r.sub == 2 then
    if Q.Places.Guarded(x.well) then Q:Print(L[Q.Places.NAMES[x.well.kind] or "Moonwell"] .. ": " .. L["Careful: the other side's people stand near it."]) end
    return lead(x.well, L[Q.Places.NAMES[x.well.kind] or "Moonwell"] .. ": " .. x.title, auto)
  end
  -- (bought, and still in the mail: to the mailbox)
  if r.sub == 1 then
    local rec = D:Ready() and D.db.recipe and D.db.recipe[x.spell]
    for it, q in pairs(rec and rec.re or {}) do
      local box = DK.Have(it) < q * (x.made or 1) and PG.InMail(it) and DK.Mailbox()
      if box then return lead(box, L["Mailbox: what you bought"], auto) end
    end
  end
  local ah = DK.Nearest()
  return ah and lead(ah.p, L("Auction house: %s", ah.name or ""), auto) or false
end
-- leads to the stop you're at; again: you pressed for it
function start(new, auto)
  local r = DP.Run()
  local x = r and r.stops[r.at]
  if not x then return end
  quiet()
  local k = DP.Task(x.key)
  if x.key == "bags" then r.led = DK.Go(auto) or nil
  elseif x.spell then
    if new and Q.MyCraft and Q.MyCraft.Set then
      local e = Q.MyCraft.Find(x.spell)
      if not e or (e.n or 0) < x.made then pcall(Q.MyCraft.Set, x.spell, x.made) end
    end
    if x.well then well(r, x, auto) elseif x.p then lead(x.p, x.title, auto) end
    Q.char.profMine = true
    Q.Hub.Show("prof")
  elseif x.cat == "quest" then route()
  elseif k and k.place or x.place then
    local s = k and k.place or x.place
    hold()
    GR.Start(s)
    local g = GR.On()
    r.mode = g and { g.i, g.cx, g.cy } or nil
  elseif x.p then lead(x.p, x.title, auto)
  elseif k and k.way then k.way.go(); Q.Hub.Show("eco") end
  Q:Print(L("Step %d of %d: %s.", r.at, #r.stops, x.title))
end
function DP.Again() if DP.Run() then start(false) end end
-- writes down what this stop brought
local function close()
  local r = DP.Run()
  local x = r.stops[r.at]
  local g = DP.Got()
  r.got[r.at], r.spent[r.at] = g or 0, r.secs or 0
  if x.mail and r.due then r.mailed = r.mailed + x.gold end
  -- (a farm: your own number from now on)
  if g and not x.once and (r.secs or 0) >= 300 then
    local t = real()
    local o = type(t[x.key]) == "table" and t[x.key] or { 0, 0 }
    local a, b = (tonumber(o[1]) or 0) + g, (tonumber(o[2]) or 0) + r.secs
    -- (the last ten hours count: older ones fade)
    if b > 36000 then a, b = a * 36000 / b, 36000 end
    t[x.key] = { a, b }
  end
end
function DP.Next()
  local r = DP.Run()
  if not r then return end
  DP.Forget()
  if r.at <= #r.stops then close() end
  -- (a craft that can't be made again yet: on to the next)
  local i = r.at + 1
  while r.stops[i] and r.stops[i].spell and cooling(r.stops[i].spell) do r.stops[i].skipped = true; r.got[i], r.spent[i] = 0, 0; i = i + 1 end
  if i > #r.stops then
    quiet()
    giveBack(r)
    r.at, r.due = #r.stops + 1, nil
    local sum = 0
    for _, v in pairs(r.got) do sum = sum + (tonumber(v) or 0) end
    Q:Print(L("Today's plan is done: %s came in.", PG.Coin(sum)))
    changed()
    return
  end
  begin(i)
end
function DP.Skip()
  local r = DP.Run()
  if r and r.at <= #r.stops then r.stops[r.at].skipped = true; DP.Next() end
end
function DP.More(sec) local r = DP.Run(); local x = r and r.stops[r.at]; if x and not x.once then x.gold = x.gold * (x.n + sec) / x.n; x.n = x.n + sec; r.due = nil; changed() end end
function DP.Stop(old)
  local d = DP.Cfg()
  if not d.run then return end
  if not old and d.run.at <= #d.run.stops and (d.run.secs or 0) >= 300 then close() end
  quiet()
  giveBack(d.run)
  d.run = nil
  prune()
  changed()
end
function DP.Finished() local r = DP.Run(); return r ~= nil and r.at > #r.stops end
-- of the run: what came in, what was planned for it, what the rest of the day still brings into your hands, what you found and still carry, what is to come by mail
function DP.Sum()
  local r = DP.Run()
  if not r then return 0, 0, 0, 0, 0 end
  local got, plan, rest, mail = 0, 0, 0, r.mailed
  for i, x in ipairs(r.stops) do
    if i < r.at then
      got = got + n0(r.got[i])
      if not x.mail and not x.skipped then plan = plan + x.gold end
    elseif x.mail then mail = mail + x.gold
    elseif i == r.at then
      local g = DP.Got() or 0
      got = got + g; rest = rest + max(0, x.gold - g)
    else rest = rest + x.gold end
  end
  return got, plan, rest, inHand(r), mail
end

-- ------------------------------------------------------------------ it ticks itself off
local function here(x)
  local farm = x.key:sub(1, 1) == "p" or x.key:sub(1, 1) == "e"
  if x.p and farm then
    local h = D:PlayerPos()
    if h and h.i == x.p.i and (h.x - x.p.x) ^ 2 + (h.y - x.p.y) ^ 2 < (x.key:sub(1, 1) == "p" and 300 or 60) ^ 2 then return true end
    local ok, inside = pcall(IsInInstance or function() end)
    return x.key:sub(1, 1) == "e" and ok and inside == true
  end
  return true
end
local seen
function DP.Tick()
  local r = DP.Run()
  local t = GetTime and GetTime() or 0
  local gap = seen and max(0, min(5, t - seen)) or 0
  seen = t
  local x = r and r.stops[r.at]
  if not x then return end
  r.last = clock()
  if x.key ~= "bags" and not r.there and here(x) then
    r.there = true
    local day = LE.Day()
    local a, q = income(day)
    r.coin = { a, q, day }
    DP.Bags()
    if (r.sub or 1) == 1 and not x.once then r.sub = 2 end
    if x.p and x.key:sub(1, 1) == "e" then unlead() end
    changed()
  end
  if r.there then r.secs = (r.secs or 0) + gap end
  if x.well and (r.sub or 1) == 1 and mats(x) then well(r, x, true); changed()
  elseif x.well and r.sub == 2 then
    -- (sold or put in the bank on the way; looked at twice: while it is being made they are gone, too)
    r.lack = not mats(x) and (tonumber(r.lack) or 0) + 1 or nil
    if r.lack and r.lack > 2 then well(r, x, true); changed() end
  end
  local due
  if not x.once then due = (r.secs or 0) >= x.n
  elseif x.ids then
    due = true
    for _, id in ipairs(x.ids) do if (Q.Quests.log or {})[id] then due = false end end
  else due = r.made == true end
  if due and not r.due then r.due = true; r.sub = #(x.steps or {}); changed() end
  if r.due and not r.asked then DP.Ask() end
end
-- how many things worth selling you carry
local function carried() local n = 0; for _, e in ipairs((NW.BagGain())) do n = n + e.n end return n end
Q:On("AUCTION_HOUSE_SHOW", function() local r = DP.Run(); local x = r and r.stops[r.at]; if x and x.well and r.sub == 3 then r.had = DK.Have(x.item) end if x and x.key == "bags" then r.there, r.sub = true, 2; r.had = carried(); changed() end end)
-- (the mailbox is emptied: on to what is still missing, or to the well)
Q:On("MAIL_CLOSED", function()
  Q.After(1, function()
    local r = DP.Run()
    local x = r and r.stops[r.at]
    if x and x.well and (r.sub or 1) == 1 then well(r, x, true); changed() end
  end)
end)
Q:On("AUCTION_HOUSE_CLOSED", function()
  Q.After(1, function()
    local r = DP.Run()
    local x = r and r.stops[r.at]
    -- (put something up: done; only looked: not yet)
    if x and x.key == "bags" and r.had then if carried() < r.had then r.made = true end r.had = nil; DP.Tick()
    elseif x and x.well and (r.sub or 1) == 1 then well(r, x, true)
    elseif x and x.well and r.sub == 3 and r.had then if DK.Have(x.item) < r.had then r.made = true end r.had = nil; DP.Tick() end
  end)
end)
Q:On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spell)
  if Q.Secret(unit) or unit ~= "player" or Q.Secret(spell) then return end
  -- (made, not found)
  if D:Ready() and D.db.recipe and D.db.recipe[spell] then DP.Bags(); shut = GetTime and GetTime() or 0 end
  local r = Q.char and type(Q.char.save) == "table" and type(Q.char.save.day) == "table" and Q.char.save.day.run
  local x = type(r) == "table" and type(r.stops) == "table" and r.stops[r.at]
  DP.Made(spell)
  if x and x.spell == spell then r.casts = (r.casts or 0) + 1; r.sub = 2; 
    if r.casts >= (x.made or 1) then
      -- (made at a well: it still has to go to the auction house)
      if x.well and x.item and DK.Nearest() then r.sub = 3; well(r, x, true); changed() else r.made = true end
    end
  end
end)
do
  local acc = 0
  local f = Q.Worker()
  DP.ticker = f
  f:SetScript("OnUpdate", function(_, el)
    acc = acc + (el or 0)
    if acc < 2 then return end
    acc = 0
    if Q.char and type(Q.char.save) == "table" and type(Q.char.save.day) == "table" and Q.char.save.day.run and D:Ready() then DP.Tick() end
  end)
end

-- ------------------------------------------------------------------ between two stops: a small window
local T = Q.T
local win
local W = 380
local function make()
  win = CreateFrame("Frame", "QuesticusDayNext", UIParent)
  win:Hide()
  win:SetFrameStrata("DIALOG"); win:SetFrameLevel(138)
  win:SetSize(W, 150); win:SetPoint("CENTER", 0, 150)
  win:SetClampedToScreen(true); win:EnableMouse(true); win:SetMovable(true); win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", function(s) s:StartMoving() end)
  win:SetScript("OnDragStop", function(s) s:StopMovingOrSizing() end)
  T.RFill(win, T.c.bg, 8); T.Border(win, T.c.accent, 8, 1)
  win.head = T.Text(win, 15, T.c.accent); win.head:SetPoint("TOPLEFT", 16, -14); win.head:SetWidth(W - 32); win.head:SetWordWrap(true)
  win.text = T.Text(win, 13, T.c.text); win.text:SetWidth(W - 32); win.text:SetWordWrap(true)
  win.ready = 0
  local function press(fn) return function() if (GetTime and GetTime() or 0) < win.ready then return end win:Hide(); fn() end end
  win.yes = T.Button(win, "", 150, 30); win.yes:SetPoint("BOTTOMLEFT", 16, 14)
  T.SetBorderColor(win.yes, T.c.accent[1], T.c.accent[2], T.c.accent[3], 1)
  win.yes:SetScript("OnClick", press(function() DP.Next() end))
  win.more = T.Button(win, L["15 min more"], 104, 30); win.more:SetPoint("BOTTOMLEFT", 172, 14)
  win.more:SetScript("OnClick", press(function() DP.More(DP.STEP) end))
  win.no = T.Button(win, L["Later"], W - 32 - 266, 30); win.no:SetPoint("BOTTOMRIGHT", -16, 14)
  win.no:SetScript("OnClick", function() win:Hide() end)
  if UISpecialFrames then table.insert(UISpecialFrames, "QuesticusDayNext") end
end
function DP.Win() return win ~= nil and win:IsShown() and win or nil end
local function high(f) local h = f:GetStringHeight(); return type(h) == "number" and not Q.Secret(h) and max(12, h) or 28 end
function DP.Ask()
  local r = DP.Run()
  local x = r and r.stops[r.at]
  if not x or Q.Ask.Busy("run") or QuesticusTalentDue and QuesticusTalentDue:IsShown() or QuesticusAsk and QuesticusAsk:IsShown() then return end
  if not win then make() end
  r.asked = r.at
  local g = DP.Got()
  local n = r.stops[r.at + 1]
  win.head:SetText(x.once and L("Done: %s", x.title) or L("Time's up: %s", x.title))
  win.text:SetText((g and L("%s came in.", PG.Coin(g)) or L["The gold comes by mail when it sells."]) .. " " .. (n and L("Next: %s.", n.title) or L["That was the last one for today."]))
  win.text:ClearAllPoints(); win.text:SetPoint("TOPLEFT", 16, -(14 + high(win.head) + 7))
  win.yes:SetText(n and L["On to the next"] or L["Finish the day"])
  win.more:SetShown(not x.once)
  win:SetHeight(14 + high(win.head) + 7 + high(win.text) + 14 + 30 + 14)
  T.Scale(win, min(1.4, max(1, Q.db.guide.scale or 1)))
  win.ready = (GetTime and GetTime() or 0) + 0.6
  win:Show()
end
Q:On("QC_DAYPLAN", function()
  local r = DP.Run()
  if r and r.asked and r.asked ~= r.at or r and not r.due then r.asked = nil end
  if win and win:IsShown() and not (r and r.due) then win:Hide() end
  if Q.Hub and Q.Hub.Shown("eco") then Q.Hub.Soon(0.05) end
end)
-- (back in the game: the arrow leads on where you were; a plan left lying for hours is over)
local back
Q:On("QC_READY", function()
  if back then return end
  back = true
  Q.After(5, function()
    local r = DP.Run()
    if not r then prune() return end
    if clock() - n0(r.last) > 6 * 3600 then
      DP.Stop(true)
      Q:Print(L["Your plan of last time has ended. Economics, Save for something: make a new one."])
    elseif r.at <= #r.stops and r.stops[r.at].well then if not r.made then well(r, r.stops[r.at], true) end
    elseif r.at <= #r.stops and not r.there then
      local x = r.stops[r.at]
      if x.key == "bags" or x.p and x.key:sub(1, 1) == "e" then start(false, true) end
    end
  end)
end)
