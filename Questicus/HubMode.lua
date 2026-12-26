-- The big window's page "Mode" (user 2026-12-26: "Yes build it like this"): on the left the modes, on the right what the one you look at
-- does, setting by setting. Gold: changed by you. What there is to a mode: Modes.lua.
local Q = Questicus
local L = Q.L
local T = Q.T
local HB = Q.Hub
local MO = Q.Modes
local floor, max = math.floor, math.max

-- { setting, name, { { value, name, tip } ... }, own = only in your own modes }
local PICKS = {
  { "style", "Slow quests", { { "speed", "Only quick ones", "Only quests that are worth the walk." }, { "balanced", "Leave out the slowest" }, { "complete", "Take them all" } } },
  { "levelRange", "Quests up to this many levels above you", { { 1, "+1" }, { 2, "+2" }, { 3, "+3" }, { 4, "+4" } } },
  { "levelBelow", "And this many levels below you", { { 0, "Any XP", "Everything that still gives experience." }, { 2, "-2" }, { 3, "-3" }, { 5, "-5" }, { 8, "-8" } } },
  { "xp", "Experience", { { 1, "Low" }, { 2, "Normal" }, { 3, "Top priority" } } },
  { "gold", "Gold", { { 1, "Low" }, { 2, "Normal" }, { 3, "High" } } },
  { "gear", "Detour for an upgrade", { { "route", "Route me to them", "Quests and vendors with upgrades get a higher priority." }, { "onway", "Only on the way", "Show upgrades, but never detour for them." }, { "off", "Don't bother" } } },
  { "elite", "Elite quests", { { "solo", "Solo only", "Skip quests with elite targets or elites around the objectives." }, { "some", "Easy elites", "Elite quests you can solo or duo near your level." }, { "group", "Group quests", "Include elite group quests." } } },
  { "breadcrumbs", "Breadcrumb quests (the ones that send you to a new place)", { { "skip", "Skip" }, { "useful", "When useful", "Take them when the route goes there anyway." }, { "all", "All of them" } } },
  { "unguided", "New quests", { { false, "Picked up on the way" }, { true, "Never suggested" } }, own = true },
}
local TICKS = {
  { "dungeons", "Dungeon quests", "Pick them up on the way, do them with a group." },
  { "allInZone", "Finish a zone's quests before moving on" },
  { "stayInZone", "Quest the zone I'm in first", "The quests of the zone you're in come before moving on to the next one." },
  { "gray", "Gray (low level) quests too" },
  { "books", "Library books", "Picks up library books in each zone and hands them in for the rewards." },
  { "secrets", "Secrets and hidden quests", "WoW Forever's secret chains and hidden quests: sleeping bag, torch, Alcaz and more." },
  { "companions", "Companions from vendors", "Routes you to vendors that sell companions (pets) you don't have yet, when you can afford them." },
  { "explore", "Explore the whole zone along the way", "Uncovers every area of the zone you're questing in (exploration XP, the Explorer achievements)." },
  { "repeatable", "Repeatable quests and reputation turn-ins" },
  { "rep", "Prefer quests with reputation rewards" },
  { "classQuests", "Class quests (spells, class items)" },
  { "profQuests", "Profession quests" },
  { "cooking", "Cooking and recipe quests", "Off: skipped unless a chain needs them for gear or a dungeon (the step says why)." },
  { "escort", "Escort quests", "Off: never on your route (unless you add one yourself, or it's a dungeon quest in dungeon mode)." },
  { "seasonal", "Holiday / seasonal quests" },
  { "pvp", "PvP and battleground quests", "Warsong Gulch, Arathi Basin, Alterac Valley, Darkspear Islands and other PvP quests. Off by default." },
  { "forever", "WoW Forever's new zones and quests" },
  { "legacy", "Classic (legacy) zones and routes" },
  { "collectibles", "Show rares and notable drops on the map" },
}
MO.PICKS, MO.TICKS = PICKS, TICKS

local LEFT = 230
HB.Page({ key = "mode", order = 1.2, title = "Mode", icon = "Interface\\Icons\\Ability_Rogue_Sprint", enter = function() HB.St("mode").pick, HB.St("mode").sure = nil, nil end, draw = function(c, w)
  local st = HB.St("mode")
  if not st.pick or not MO.Known(st.pick) then st.pick = MO.Cur() end
  local key, cur, now = st.pick, MO.Cur(), MO.Now()
  local top = c:Head(L["Mode"], L["How your route picks quests. Every mode keeps the changes you make to it."], w)
  local function look(k) return function() st.pick, st.sure = k, nil; HB.Soon() end end
  -- the modes
  local y = top
  for _, k in ipairs(MO.All()) do
    c:Card(0, y, LEFT, 52, { sel = k == key, fn = look(k), tip = { MO.Name(k), MO.Text(k) } })
    c:Text(12, y + 8, LEFT - 24 - (k == cur and 70 or 0), MO.Name(k), 14, k == cur and "gold" or "text")
    if k == cur then c:Text(LEFT - 10, y + 10, 70, L["You play it"], 11, "gold", { right = true }) end
    c:Text(12, y + 29, LEFT - 24, MO.Text(k), 11, "dim")
    y = y + 58
  end
  if #MO.Cfg().own < MO.OWN then
    c:Button(0, y + 2, LEFT, 24, L("Make my own from %s", MO.Name(key)), function() local k = MO.MakeOwn(key, L["My mode"]); if k then look(k)() end end,
      { tip = { L("Make my own from %s", MO.Name(key)), L["A copy with a name of yours. Change what you like; the mode it came from stays as it is."] } })
    y = y + 32
  end
  if now then
    local _, h = c:Text(0, y + 8, LEFT, L("Just for now: %s", now.text), 12, "gold", { wrap = true, lines = 2 })
    c:Button(0, y + 16 + h, LEFT, 24, L("Back to %s", MO.Name()), function() MO.Back(); HB.Soon() end)
    y = y + h + 48
  end
  local low = y
  -- the one you look at
  local x, rw = LEFT + 22, w - LEFT - 22
  y = top
  local bx = x + rw
  if MO.IsOwn(key) then
    bx = bx - c:Button(bx, y, 0, 24, st.sure and L["Really delete it?"] or L["Delete"], function()
      if st.sure then MO.Drop(key); st.pick, st.sure = nil, nil else st.sure = true end
      HB.Soon()
    end, { right = true }) - 6
  end
  local n = MO.Changes(key)
  if n > 0 then bx = bx - c:Button(bx, y, 0, 24, L["Back to how it came"], function() MO.Reset(key); HB.Soon() end, { right = true, tip = L["Takes back the changes shown in gold."] }) - 6 end
  if key ~= cur or now then bx = bx - c:Button(bx, y, 0, 24, L["Play this mode"], function() MO.Pick(key); HB.Soon() end, { right = true, sel = true }) - 6 end
  -- (long words on the buttons: the name gets a line of its own)
  if bx - x < 140 then y = y + 30; bx = x + rw end
  if MO.IsOwn(key) then
    c:Input(x, y, math.min(200, bx - x), 24, MO.Name(key), function(t) MO.Rename(key, t); HB.Soon() end, { hint = L["My mode"], tip = L["Its name"] })
  else c:Text(x, y + 2, bx - x, MO.Name(key), 16, "accent") end
  local _, h = c:Text(x, y + 32, rw, MO.Text(key), 12, "dim", { wrap = true, lines = 2 })
  y = y + 32 + h + 12
  local function set(k, v) return function() MO.Set(key, k, v); HB.Soon() end end
  for _, p in ipairs(PICKS) do
    if not p.own or MO.IsOwn(key) then
      local v, tabs = MO.Get(key, p[1]), {}
      for i, o in ipairs(p[3]) do tabs[i] = { L[o[2]], set(p[1], o[1]), v == o[1], o[3] and { L[o[2]], L[o[3]] } or nil } end
      local left = c:Tabs(x + rw, y, tabs)
      -- (long words: the name on a line of its own)
      local room = left - x - 10
      if room < 130 then
        c:Text(x, y + 30, rw, L[p[2]], 12, MO.Changed(key, p[1]) and "gold" or "text")
        y = y + 52
      else
        local _, th = c:Text(x, y + 5, room, L[p[2]], 12, MO.Changed(key, p[1]) and "gold" or "text", { wrap = true, lines = 2 })
        y = y + max(32, th + 12)
      end
    end
  end
  y = y + 8
  local cw = floor((rw - 16) / 2)
  for i, t in ipairs(TICKS) do
    local on = MO.Get(key, t[1]) and true or false
    local tx, ty = x + (i % 2 == 0 and cw + 16 or 0), y + floor((i - 1) / 2) * 34
    c:Card(tx, ty, cw, 30, { flat = true, fn = set(t[1], not on), tip = t[3] and { L[t[2]], L[t[3]] } or { L[t[2]] } })
    c:Switch(tx + 4, ty + 7, on, set(t[1], not on))
    c:Text(tx + 46, ty + 8, cw - 52, L[t[2]], 12, MO.Changed(key, t[1]) and "gold" or "text")
  end
  y = y + floor((#TICKS + 1) / 2) * 34 + 6
  c:Text(x, y, rw, L["Gold: changed by you. Dungeon, farm and event stay out of this: they lie on top of a mode, just for now."], 11, "dim", { wrap = true, lines = 2 })
  return max(low, y + 34)
end })
Q:On("QC_MODE_CHANGED", function() if HB.Shown("mode") then HB.Soon() end end)
