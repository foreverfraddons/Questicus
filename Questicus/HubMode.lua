-- The big window's page "Your guide" (user 2026-12-27, design C "Put it on your route": "one panel/area to setup the guided version and create a tailor
-- version for each person"): Guide me or My quests, your profiles, what is on your route and what is left out, in which order, up to which level,
-- and what is done for you. One click on a tile moves it. All of it lives in Q.prefs (Modes.lua, Profiles.lua); nothing else decides.
local Q = Questicus
local L = Q.L
local T, P, QS = Q.T, Q.Planner, Q.Quests
local HB, MO, PF, GD = Q.Hub, Q.Modes, Q.Profiles, Q.Guide
local floor, max, min, ceil = math.floor, math.max, math.min, math.ceil

-- the signs in Media/tiles.tga (tools/draw_tiles.py), 8 in a row
local SIGN = {}
for i, n in ipairs({ "long", "snail", "gray", "two", "group", "gate", "star", "hammer", "pot", "walk", "loop", "flag", "snow", "swords", "sign", "isle", "map", "shield", "bend",
  "book", "key", "paw", "compass", "leaf", "skull", "wing", "stone", "take", "give", "chest", "lead", "quest" }) do
  local x, y = (i - 1) % 8, floor((i - 1) / 8)
  SIGN[n] = { x / 8, (x + 1) / 8, y / 4, (y + 1) / 4 }
end
local TILES = Q.MEDIA .. "tiles"

-- ------------------------------------------------------------------ the tiles
-- { sign, name, what it does, on(prefs), set(prefs, on), after = what else has to know }
-- (on() reads any profile's settings, not only yours: a setting it doesn't have is as it comes)
local function flag(k, d) return function(p) if p[k] == nil then return d end return p[k] == true end, function(p, v) p[k] = v end end
local function tile(sign, name, text, on, set, after) return { sign = sign, name = name, text = text, on = on, set = set, after = after } end
local function plain(sign, name, text, k, d, after) local on, set = flag(k, d); return tile(sign, name, text, on, set, after) end
local function pins() Q.Pins:RefreshWorld() end
local ROUTE = {
  -- (two tiles, one setting: the second one is a step further than the first)
  tile("long", "Long quests", "Quests with a longer walk or a lot to kill, when they still pay for the time.", function(p) return p.style ~= "speed" end,
    function(p, v) p.style = v and "balanced" or "speed" end),
  tile("snail", "The slowest quests", "Every quest, also those that take far more time than they give.", function(p) return p.style == "complete" end,
    function(p, v) p.style = v and "complete" or "balanced" end),
  -- (and "Down to this many below me" the other way round: the two never say the opposite of each other)
  tile("gray", "Grey quests", "Quests far below your level. They give almost no experience, but you see every story.", function(p) return p.gray == true end,
    function(p, v) p.gray = v; if v then p.levelBelow = 0 end end),
  tile("two", "Elites for one or two", "Elite quests near your level that you can do alone or with one friend.", function(p) return p.elite == "some" or p.elite == "group" end,
    function(p, v) p.elite = v and "some" or "solo" end, function() Q.char.groupNow = nil end),
  tile("group", "Group quests", "Elite quests that need a full group. You find the group.", function(p) return p.elite == "group" end,
    function(p, v) p.elite = v and "group" or "some" end, function() Q.char.groupNow = nil end),
  plain("gate", "Dungeon quests", "Picked up on the way and kept in your log until you go there with a group.", "dungeons", false),
  plain("star", "Class quests", "Quests for your class: new spells, pets, stances and class items. When one opens, a card shows what it gives and asks when you want to do it.", "classQuests", true),
  plain("hammer", "Profession quests", "Quests that raise a profession or teach you a recipe.", "profQuests", false),
  plain("pot", "Cooking quests", "Quests for recipes and food. Left out, one still comes along when a gear or dungeon chain needs it.", "cooking", true),
  plain("walk", "Escort quests", "You walk somebody to safety. You are asked before one begins.", "escort", true),
  plain("loop", "Repeatable quests", "Quests you can hand in again and again, when you pass by.", "repeatable", false),
  plain("flag", "Reputation quests", "Quests that raise a reputation come before others that pay the same.", "rep", false),
  plain("snow", "Holiday quests", "While a holiday is on, its quests are mixed in.", "seasonal", false, function() Q.Events.Reset() end),
  plain("swords", "PvP quests", "Battleground quests and quests that lead you into contested ground.", "pvp", false),
  tile("sign", "Quests to a new place", "The ones that only send you to the next town. Taken when your route goes there anyway.", function(p) return p.breadcrumbs ~= "skip" end,
    function(p, v) p.breadcrumbs = v and (p.style == "complete" and "all" or "useful") or "skip" end),
  -- (one of the two is always on: without both there is no zone left to quest in)
  tile("isle", "WoW Forever zones", "The new zones like Zephras Isle, Riverglades and Hyjal, and their quests.", function(p) return p.forever ~= false end,
    function(p, v) p.forever = v; if not v then p.legacy = true end end),
  tile("map", "Classic zones", "The zones and quests that were always there.", function(p) return p.legacy ~= false end,
    function(p, v) p.legacy = v; if not v then p.forever = true end end),
  tile("shield", "Gear upgrades", "Quests with something better than you wear count for more.", function(p) return p.gear ~= "off" end,
    function(p, v) p.gear = v and "onway" or "off" end),
  tile("bend", "Detours for upgrades", "A better piece is worth an extra walk, to a quest or to a vendor.", function(p) return p.gear == nil or p.gear == "route" end,
    function(p, v) p.gear = v and "route" or "onway" end),
  plain("book", "Library books", "Books lying around in each zone. A librarian pays for each set.", "books", false),
  plain("key", "Secrets", "Hidden quest chains and collectibles, step by step. Only solved ones.", "secrets", false),
  plain("paw", "Companions", "Vendors with a pet you don't have yet, when you can afford it.", "companions", false),
  plain("compass", "New places", "Short bends that uncover the whole map. Each new place gives a little experience.", "explore", false),
  tile("leaf", "Herbs and ore", "What lies close to your route, when you can gather it. EverArrow leads you there.", function(p) return p.gather == true end,
    function(p, v) p.gather = v end, function(v) Q.Gather.SetOn(v) end),
  plain("skull", "Rares", "Rare creatures and what they drop, shown on your map.", "collectibles", false, pins),
  plain("wing", "Flight paths", "Flies where that is faster than walking, with the flight masters you know.", "flights", true),
  tile("stone", "Hearthstone", "Used where it saves the most walking. You are told when to set a new home.", function(p) return p.hearth ~= false end,
    function(p, v) p.hearth = v end, function(v) Q.Flight.SetHearth(v) end),
}
local DOES = {
  plain("take", "Takes quests", "Quests of your route are accepted when you talk to somebody. Hold Shift to do one yourself.", "autoAccept", false),
  plain("give", "Hands in quests", "Finished quests are handed in when you talk to somebody. Hold Shift to do one yourself.", "autoTurnIn", false),
  plain("wing", "Starts my flight", "At the flight master the flight of your route starts by itself. Hold Shift to choose yourself.", "autoFly", false),
  plain("chest", "Marks the best reward", "The best reward for your spec is marked. You confirm it.", "autoReward", false),
  tile("gate", "Leads through dungeons", "Inside a dungeon the route is the run itself: bosses, doors, quests and the way out.", function(p) return p.runGuide ~= false end,
    function(p, v) if v then p.runGuide = nil else p.runGuide = false end end),
  tile("lead", "Follows my leader", "In a party whose leader uses Questicus you are asked to follow the same route.", function(p) return p.partySync ~= false end,
    function(p, v) p.partySync = v end, function(v) if not v and P.sync then Q.Party.Stop() end end),
}
local ORDERS = {
  { "best", "Most efficient", "The shortest way through everything on your route." },
  { "low", "Lowest level first", "Green quests before yellow and orange ones, so none turns grey and gets left behind. It does the zone you're in, then goes on to the next one." },
  { "zone", "Zone by zone", "Every quest of a zone before you move on." },
}
local UP = { 1, 2, 3, 4 }
local DOWN = { 0, 2, 3, 5, 8 }
local RT = { ROUTE = ROUTE, DOES = DOES, ORDERS = ORDERS }
Q.RouteTiles = RT
-- how many of them a profile has on its route, of how many
function RT.Count(p) local n = 0; for _, t in ipairs(ROUTE) do if t.on(p) then n = n + 1 end end return n, #ROUTE end
function RT.Order(p) for _, o in ipairs(ORDERS) do if o[1] == p.order then return L[o[2]] end end return L[ORDERS[1][2]] end
function RT.Set(t, v) t.set(Q.prefs, v); if t.after then t.after(v) end MO.Tell() end

-- ------------------------------------------------------------------ the profiles
local SHOWN = 3
local function profiles(c, w, y, st)
  local cur = PF.Own()
  if not cur then return y end
  local list = {}
  for _, p in ipairs(PF.List()) do list[#list + 1] = p end
  -- (folded: the first ones, always with the one you play)
  local more = #list > SHOWN
  if more and not st.all then
    local _, at = PF.Find(cur.id)
    if at > SHOWN then list[SHOWN] = cur end
    for i = #list, SHOWN + 1, -1 do list[i] = nil end
  end
  local bw = 86
  local left = w - 2 * bw - 18
  local cw = floor((left + 8) / SHOWN) - 8
  for i, p in ipairs(list) do
    local x, cy = ((i - 1) % SHOWN) * (cw + 8), y + floor((i - 1) / SHOWN) * 70
    local on, sure = p == cur, st.sure == "del" .. p.id
    local d = on and Q.prefs or p.data.prefs
    local n, all = RT.Count(d)
    c:Card(x, cy, cw, 62, { on = on, fn = function() if not on and PF.Use(p.id) then st.sure = nil; HB.Say(L("This character plays \"%s\" now.", p.name)) end HB.Soon() end,
      tip = { p.name, on and L["This character plays it."] or L["Click: this character plays it. What it has now stays in its own profile."], L("%d of %d things on its route, order: %s", n, all, RT.Order(d)),
        L("Used by %s.", PF.UsedBy(p, 12)), PF.IsStart(p) and L["New characters are offered this one first."] or nil } })
    local dw = 0
    if not on then
      dw = c:Button(x + cw - 6, cy + 6, 0, 20, sure and L["Really?"] or L["Delete"], function() if sure then PF.Delete(p.id); st.sure = nil else st.sure = "del" .. p.id end HB.Soon() end,
        { right = true, dim = not sure, tip = { L["Delete"], L["Characters that use it keep their settings, in a profile of their own."] } }) + 6
    end
    c:Text(x + 10, cy + 8, cw - 20 - dw, p.name, 14, on and "gold" or "text")
    c:Text(x + 10, cy + 26, cw - 20, PF.UsedBy(p, 2), 11, "dim")
    local sx = x + 10
    for _, t in ipairs(ROUTE) do
      if t.on(d) and sx + 14 <= x + cw - 8 then c:Icon(sx, cy + 42, 13, TILES, nil, { coord = SIGN[t.sign], color = on and "gold" or "accent" }); sx = sx + 16 end
    end
  end
  local bx = left + 10
  c:Button(bx, y, bw, 28, L["New"], function() if PF.New() then st.name = true end HB.Soon() end, { tip = { L["New"], L["A copy of this one to change on its own. This character plays it."] } })
  c:Button(bx + bw + 8, y, bw, 28, L["Rename"], function() st.name = not st.name or nil; HB.Soon() end, { sel = st.name, tip = { L["Rename"], L["Its name, and which one new characters are offered first."] } })
  c:Button(bx, y + 34, bw, 28, L["Import"], function() PF.ShowImport() end, { tip = { L["Import"], L["Paste a profile's text. It's added as a new one, none of yours is written over."] } })
  c:Button(bx + bw + 8, y + 34, bw, 28, L["Share"], function() PF.ShowExport(cur) end, { sel = true, tip = { L["Share"], L["Your profile as a text to copy: for a friend, or as a backup. Your look is in it too."] } })
  y = y + ceil(#list / SHOWN) * 70
  if more then
    c:Button(0, y, 0, 22, st.all and L["Show fewer"] or L("Show all %d", #PF.List()), function() st.all = not st.all or nil; HB.Soon() end)
    y = y + 30
  end
  if st.name then
    c:Input(0, y, min(240, cw), 26, cur.name, function(t) PF.Rename(cur, t); st.name = nil; HB.Soon() end, { hint = L["My profile"], tip = L["Its name"], max = PF.NAME })
    c:Button(min(240, cw) + 8, y, 0, 26, L["For new characters"], function() PF.SetStart(cur); HB.Soon() end, { sel = PF.IsStart(cur), tip = { L["For new characters"], L["A new character is offered this one first. Without it, the one you played last."] } })
    y = y + 34
  end
  return y + 4
end

-- ------------------------------------------------------------------ what is on the route
local TW, TH = 88, 72
-- the tiles of a list from x, y on; returns the y below
local function tiles(c, x, y, w, list, st, one)
  local per = max(1, floor((w + 6) / (TW + 6)))
  local tw = floor((w + 6) / per) - 6
  for i, t in ipairs(list) do
    local tx, ty = x + ((i - 1) % per) * (tw + 6), y + floor((i - 1) / per) * (TH + 6)
    local on = t.on(Q.prefs)
    c:Card(tx, ty, tw, TH, { sel = on, fn = function() RT.Set(t, not on); HB.Soon() end,
      tip = { L[t.name], L[t.text], one and (on and L["On. Click to turn it off."] or L["Off. Click to turn it on."]) or on and L["Click to leave it out."] or L["Click to take it along."] } })
    c:Icon(tx + floor((tw - 26) / 2), ty + 8, 26, TILES, nil, { coord = SIGN[t.sign], color = on and "gold" or "dim" })
    c:Text(tx + 4, ty + 39, tw - 8, L[t.name], 11, on and "text" or "dim", { wrap = true, lines = 2, center = true })
  end
  return y + ceil(#list / per) * (TH + 6)
end
local function shelf(c, y, w, title, hint, list, st, on, one)
  local card = c:Card(0, y, w, 40, { under = true, line = on and "accent" or nil, fill = on and "bg2" or "bg" })
  c:Text(12, y + 10, floor(w * 0.56), title, 14, on and "gold" or "text")
  c:Text(w - 14, y + 13, floor(w * 0.4) - 6, hint, 11, "dim", { right = true })
  local low = #list == 0 and y + 34 + 24 or tiles(c, 12, y + 34, w - 24, list, st, one)
  if #list == 0 then c:Text(12, y + 34, w - 24, on and L["Nothing yet. Click a tile below."] or L["Nothing. You take everything along."], 12, "dim") end
  card:SetHeight(low + 6 - y)
  return low + 18
end
-- the colour of a quest's level, as the game has it
local function shade(lv)
  local me = Q.player.level or 1
  if lv <= QS.GreyLevel(me) then return { 0.62, 0.6, 0.58 } elseif lv <= me - 3 then return { 0.3, 0.78, 0.3 } elseif lv <= me + 2 then return { 0.95, 0.85, 0.2 } elseif lv <= me + 4 then return { 0.95, 0.55, 0.25 } end
  return { 0.95, 0.25, 0.2 }
end
RT.Shade = shade
local function chips(c, x, y, w, list, get, set, name)
  -- (the first one has a word in it when it isn't a number)
  local word = list[1] == 0
  local bw = floor((w - (#list - 1) * 4 - (word and floor(w * 0.36) or 0)) / (word and #list - 1 or #list))
  local cx = x
  for i, v in ipairs(list) do
    local b = word and i == 1 and floor(w * 0.36) or bw
    c:Button(cx, y, b, 24, name(v), function() set(v); HB.Soon() end, { sel = get() == v, tip = word and i == 1 and { L["Any XP"], L["Everything that still gives experience."] } or nil })
    cx = cx + b + 4
  end
  return y + 30
end
local function side(c, x, y, w)
  c:Text(x, y, w, L["Order of your quests"], 14, "accent")
  y = y + 24
  local now = Q.prefs.order or "best"
  for _, o in ipairs(ORDERS) do
    local card = c:Card(x, y, w, 40, { sel = now == o[1], fn = function() if Q.prefs.order ~= o[1] then MO.Set("order", o[1]) end HB.Soon() end, tip = { L[o[2]], L[o[3]] } })
    c:Text(x + 12, y + 8, w - 24, L[o[2]], 13, now == o[1] and "gold" or "text")
    local _, h = c:Text(x + 12, y + 26, w - 24, L[o[3]], 11, "dim", { wrap = true })
    card:SetHeight(h + 34)
    y = y + h + 40
  end
  y = y + 8
  c:Text(x, y, w, L["Quest levels"], 14, "accent")
  c:Text(x, y + 22, w, L["Up to this many above me"], 11, "dim")
  y = chips(c, x, y + 38, w, UP, function() return Q.prefs.levelRange or 2 end, function(v) MO.Set("levelRange", v) end, function(v) return "+" .. v end)
  c:Text(x, y + 2, w, L["Down to this many below me"], 11, "dim")
  y = chips(c, x, y + 18, w, DOWN, function() return Q.prefs.levelBelow or 0 end, function(v) if v > 0 then Q.prefs.gray = false end MO.Set("levelBelow", v) end, function(v) return v == 0 and L["Any XP"] or "-" .. v end)
  y = y + 8
  -- what comes of it
  local steps = P.steps or {}
  local n, y0 = min(8, #steps), y
  local card = c:Card(x, y, w, 60, { under = true, fill = "bg" })
  c:Text(x + 12, y + 10, w - 24, L["Your next steps"], 14, "accent")
  if P.co and coroutine.status(P.co) ~= "dead" then c:Text(x + w - 10, y + 12, 90, L["thinking ..."], 11, "dim", { right = true }) end
  y = y + 34
  for i = 1, n do
    local s = steps[i]
    local id = s.quests and s.quests[1]
    local info = id and QS:Info(id)
    c:Card(x + 4, y, w - 8, 24, { flat = true, fn = function() HB.St("route").plan, HB.St("route").sel = steps, i; HB.Show("route") end, tip = { GD.StepText(s) } })
    c:Icon(x + 12, y + 4, 16, GD.StepIcon(s))
    c:Text(x + 34, y + 6, w - 44 - (info and 26 or 0), GD.StepText(s, true), 12, "text")
    if info and info.level and info.level > 0 then c:Text(x + w - 12, y + 6, 26, tostring(info.level), 12, shade(info.level), { right = true }) end
    y = y + 24
  end
  if n == 0 then c:Text(x + 12, y, w - 24, P.Idle() and L["Nothing is routed until you pick something."] or L["No step yet."], 12, "dim", { wrap = true }); y = y + 34 end
  card:SetHeight(y + 8 - y0)
  return y + 16
end

HB.Page({ key = "mode", order = 1.2, title = "Your guide", icon = "Interface\\Icons\\Ability_Rogue_Sprint", enter = function() local st = HB.St("mode"); st.sure, st.name, st.all = nil, nil, nil end, draw = function(c, w)
  local st = HB.St("mode")
  local now, cur = MO.Now(), MO.Cur()
  local y = c:Head(L["Your guide"], nil, w)
  -- Guide me or My quests
  local hw = floor((w - 10) / 2)
  local tall = 0
  for i, m in ipairs(MO.LIST) do
    local x, on = (i - 1) * (hw + 10), cur == m[1]
    c:Text(x + 14, y + 9, hw - 28, L[m[2]], 17, on and "gold" or "text")
    local _, h = c:Text(x + 14, y + 33, hw - 28, L[m[3]], 12, "dim", { wrap = true, lines = 2 })
    tall = max(tall, h + 44)
  end
  for i, m in ipairs(MO.LIST) do c:Card((i - 1) * (hw + 10), y, hw, tall, { on = cur == m[1], fn = function() MO.Pick(m[1]); HB.Soon() end }) end
  y = y + tall + 12
  if now then
    local bw = c:Button(w, y, 0, 24, L("Back to %s", MO.Name()), function() MO.Back(); HB.Soon() end, { right = true })
    local _, h = c:Text(0, y + 5, w - bw - 12, L("Just for now: %s", now.text) .. " " .. L["It lies on top of these settings and changes none of them."], 12, "gold", { wrap = true, lines = 2 })
    y = y + max(24, h + 6) + 10
  end
  if cur == "mine" then
    local _, h = c:Text(14, y + 14, w - 28, L["Nothing new is suggested. The quests in your log are put in the best order, with the arrow to each. Your profiles stay as they are for when you want to be guided again."], 13, "text", { wrap = true })
    c:Card(0, y, w, h + 28, { under = true, fill = "bg" })
    return y + h + 44
  end
  y = profiles(c, w, y, st)
  -- left: the tiles. right: the order, the levels, what comes of it
  local rw = max(230, min(290, floor(w * 0.32)))
  local lw = w - rw - 16
  local ins, outs = {}, {}
  for _, t in ipairs(ROUTE) do local l = t.on(Q.prefs) and ins or outs; l[#l + 1] = t end
  local ly = shelf(c, y, lw, L["On your route"], L["click one to leave it out"], ins, st, true)
  ly = shelf(c, ly, lw, L["Left out"], L["click one to take it along"], outs, st, false)
  ly = shelf(c, ly, lw, L["Questicus does it for you"], L["click to turn on or off"], DOES, st, false, true)
  local ry = side(c, lw + 16, y, rw)
  return max(ly, ry) + 4
end })
local function again() if HB.Shown("mode") then HB.Soon() end end
for _, e in ipairs({ "QC_MODE_CHANGED", "QC_SETUP", "QC_PLAN_UPDATED" }) do Q:On(e, again) end
