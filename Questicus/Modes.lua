-- Modes: how the route picks quests (user 2026-12-25: "a better mode selection, and an easy way to swap modes"; 2026-12-26: "Yes build it like this").
-- Fast, Steady, Everything, My quests, and modes of your own. A mode is a set of route settings: the one you play lives in Q.prefs, where the
-- planner has always read them; what you changed in the others waits in Q.char.modes.set. On top of a mode lies what you do "just for now":
-- a dungeon, a farm, secrets, an event, a friend's route, a pause. MO.Now() says what that is, MO.Back() ends it.
local Q = Questicus
local L = Q.L
local T, P, QS = Q.T, Q.Planner, Q.Quests
local min = math.min
local MO = {}
Q.Modes = MO

-- what belongs to a mode. The first column of every mode has all of them
MO.KEYS = { "style", "unguided", "levelRange", "levelBelow", "gray", "breadcrumbs", "allInZone", "stayInZone", "repeatable", "rep", "elite", "dungeons", "gear", "xp",
  "gold", "collectibles", "escort", "cooking", "profQuests", "seasonal", "pvp", "explore", "books", "secrets", "companions", "classQuests", "forever", "legacy" }
local function base(o, from)
  local t = {}
  for k, v in pairs(from) do t[k] = v end
  for k, v in pairs(o) do t[k] = v end
  return t
end
local STEADY = { style = "balanced", unguided = false, levelRange = 2, levelBelow = 0, gray = false, breadcrumbs = "useful", allInZone = false, stayInZone = true,
  repeatable = false, rep = false, elite = "solo", dungeons = false, gear = "route", xp = 3, gold = 2, collectibles = false, escort = true, cooking = true,
  profQuests = false, seasonal = false, pvp = false, explore = false, books = false, secrets = false, companions = false, classQuests = true, forever = true, legacy = true }
MO.BASE = {
  fast = base({ style = "speed", levelRange = 3, elite = "some", gear = "onway", gold = 1, escort = false, cooking = false }, STEADY),
  steady = STEADY,
  all = base({ style = "complete", gray = true, breadcrumbs = "all", allInZone = true, repeatable = true, rep = true, elite = "some", dungeons = true, xp = 2,
    collectibles = true, profQuests = true, seasonal = true, pvp = true, explore = true, books = true, secrets = true, companions = true }, STEADY),
  mine = base({ unguided = true }, STEADY),
}
MO.LIST = {
  { "fast", "Fast", "The quickest way up. Only quests that are worth the walk." },
  { "steady", "Steady", "Good speed, while your gear and gold keep up." },
  { "all", "Everything", "Every quest, book and secret, zone by zone." },
  { "mine", "My quests", "Only what you pick up yourself. Questicus helps you finish it." },
}
local BY = {}
for _, m in ipairs(MO.LIST) do BY[m[1]] = m end
MO.OWN = 5                               -- so many of your own

-- ------------------------------------------------------------------ what is kept
-- Q.char.modes = { cur = key, last = the one before My quests, set = { [key] = { setting = value } }, own = { { key, name, from } }, no = counter }
local EXTRA = { explore = true, books = true, secrets = true, companions = true }
-- a setting as it works: the ones nobody touched have no value of their own in the prefs
local function live(k)
  local p = Q.prefs
  if EXTRA[k] then return Q.WantExtra(k) end
  local v = p[k]
  if v == nil then return STEADY[k] end
  if k == "style" and v ~= "speed" and v ~= "complete" then return "balanced" end
  return v
end
local function cfg()
  local c = Q.char
  if type(c.modes) ~= "table" then
    -- (the first time: the mode that is closest to what you have. None of your settings is touched)
    local s = Q.prefs.style
    local key = s == "speed" and "fast" or s == "complete" and "all" or "steady"
    c.modes = { cur = key, last = key, set = {}, own = {}, no = 0 }
    if s == "custom" then
      c.modes.no = 1
      c.modes.own[1] = { key = "own1", name = L["My mode"], from = "steady" }
      c.modes.cur, c.modes.last = "own1", "own1"
    end
    if Q.prefs.unguided == true then
      -- (your log only: under it waits the mode as you had it)
      local keep = {}
      for _, k in ipairs(MO.KEYS) do keep[k] = live(k) end
      keep.unguided = false
      c.modes.set[c.modes.cur] = keep
      c.modes.cur = "mine"
    end
  end
  local m = c.modes
  m.set, m.own, m.no = m.set or {}, m.own or {}, m.no or 0
  -- (these three were one setting for every mode before: turned off, they start turned off in all of them)
  if not m.three then
    m.three = true
    local keys = { "fast", "steady", "all", "mine" }
    for _, o in ipairs(m.own) do keys[#keys + 1] = o.key end
    for _, k in ipairs({ "classQuests", "forever", "legacy" }) do
      if Q.prefs[k] == false then for _, key in ipairs(keys) do if key ~= m.cur then m.set[key] = m.set[key] or {}; if m.set[key][k] == nil then m.set[key][k] = false end end end end
    end
  end
  return m
end
MO.Cfg = cfg
local function own(key) for i, o in ipairs(cfg().own) do if o.key == key then return o, i end end end
function MO.Known(key) return BY[key] ~= nil or own(key) ~= nil end
function MO.Cur() local k = cfg().cur; return MO.Known(k) and k or "steady" end
function MO.Name(key)
  key = key or MO.Cur()
  local o = own(key)
  return o and o.name or L[(BY[key] or BY.steady)[2]]
end
function MO.Text(key)
  key = key or MO.Cur()
  local o = own(key)
  return o and L("Your own, made from %s", MO.Name(o.from)) or L[(BY[key] or BY.steady)[3]]
end
-- every mode there is, in order: keys
function MO.All()
  local out = {}
  for i, m in ipairs(MO.LIST) do out[i] = m[1] end
  for _, o in ipairs(cfg().own) do out[#out + 1] = o.key end
  return out
end
-- how a mode came: an own one, as it was made
function MO.Base(key)
  local o = own(key)
  if not o then return MO.BASE[key] or STEADY end
  local b = o.base
  if type(b) == "table" then return b end
  return MO.BASE[o.from] or STEADY
end
-- (a setting that came with a later version isn't in an own mode made before)
local function came(key, k) local v = MO.Base(key)[k]; if v == nil then v = STEADY[k] end return v end
-- a setting of a mode, and is it changed from how it came
function MO.Get(key, k)
  if key == MO.Cur() then return live(k) end
  local s = cfg().set[key]
  local v = s and s[k]
  if v == nil then v = came(key, k) end
  return v
end
function MO.Changed(key, k) return MO.Get(key, k) ~= came(key, k) end
function MO.Changes(key)
  local n = 0
  for _, k in ipairs(MO.KEYS) do if MO.Changed(key, k) then n = n + 1 end end
  return n
end
local function tell()
  QS.cache = {}
  Q:Send("QC_PREFS_CHANGED")
  Q:Send("QC_MODE_CHANGED")
  if Q.Guide then Q.Guide:Refresh() end
  if Q.Tuck then Q.Tuck.Soon() end
end
function MO.Set(key, k, v)
  -- (your log only is what My quests is: that switch is for your own modes)
  if k == "unguided" and BY[key] then return end
  if key == MO.Cur() then
    -- (the extras nobody touched go by the style: they stay as they work)
    if k == "style" then for e in pairs(EXTRA) do Q.prefs[e] = live(e) end end
    Q.prefs[k] = v
    if k == "unguided" and not v then cfg().last = key end
    tell()
    return
  end
  local c = cfg()
  c.set[key] = c.set[key] or {}
  c.set[key][k] = v
  Q:Send("QC_MODE_CHANGED")
end
-- what you changed in the mode you play goes on its shelf
local function store()
  local c, key = cfg(), MO.Cur()
  local s = {}
  for _, k in ipairs(MO.KEYS) do local v = live(k); if v ~= came(key, k) then s[k] = v end end
  c.set[key] = next(s) and s or nil
end
local function apply(key)
  local c = cfg()
  local s = c.set[key] or {}
  for _, k in ipairs(MO.KEYS) do local v = s[k]; if v == nil then v = came(key, k) end Q.prefs[k] = v end
  c.cur, c.set[key] = key, nil
  if not Q.prefs.unguided then c.last = key end
end

-- ------------------------------------------------------------------ swapping
local function clock() return GetTime and GetTime() or 0 end
MO.UNDO = 60                             -- seconds the way back stays in the guide
-- quiet: nothing in chat, no way back (setup). What runs just for now ends: you picked how your route goes. under (the key): it goes on, and
-- the new mode waits beneath it. In a dungeon the run always goes on
function MO.Pick(key, quiet, under)
  if not MO.Known(key) then return false end
  -- (your leader's route goes on until you stop following)
  if P.Syncing() then Q:Print(L("You follow %s's route - stop following first (/qc sync).", P.sync and P.sync.leader or "?")) return false end
  local c, was, now = Q.char, MO.Cur(), MO.Now()
  -- (a pause ends by itself: what it lay on is looked at next)
  local went = now ~= nil and now.key == "pause" and not under and not quiet
  if went then c.paused = nil; now = MO.Now() end
  local stays = now ~= nil and (under or Q.RunGuide ~= nil and Q.RunGuide.On() ~= nil)
  local asks = not quiet and not under and not stays and (c.today == "menu" or Q.Today.Level() and c.today ~= "quests")
  c.logOnly = nil
  if key == was and not asks and not went and (not now or stays) then return true end
  if key ~= was then store(); apply(key) end
  if not quiet and not under and not stays then
    if now then Q.Today.Menu(true) end
    -- (at 60 the menu asks what to do today: a mode is the answer "quests")
    if Q.Today.Level() then c.today, c.todayDate = "quests", date and date("%Y-%m-%d") or "" elseif c.today == "menu" then c.today, c.todayDate = nil, nil end
  end
  MO.undo = not quiet and not stays and key ~= was and { from = was, to = key, t = clock(), under = under } or nil
  if MO.undo then Q.After(MO.UNDO + 0.5, function() if Q.Guide then Q.Guide:Refresh() end end) end
  if not quiet then
    Q:Print(L("Mode: %s.", MO.Name(key)) .. " " .. (stays and L("It waits underneath: %s goes on.", now.text) or MO.Text(key)))
  end
  tell()
  return true
end
function MO.UndoShown()
  local u = MO.undo
  if u and (clock() - u.t > MO.UNDO or u.to ~= MO.Cur() or not MO.Known(u.from)) then MO.undo, u = nil, nil end
  return u
end
function MO.Undo()
  local u = MO.UndoShown()
  if not u then return end
  MO.Pick(u.from, nil, u.under)
  MO.undo = nil
  -- (it was a question's answer that swapped it: not answered then)
  local SU = Q.Setup
  local w = SU and SU.swap
  if w and w.undo == u then SU.swap = nil; if not w.had then SU.Cfg().ans[w.key] = nil end end
  if Q.Guide then Q.Guide:Refresh() end
end
-- the next one: the key, /qc mode without a name does it from a macro
function MO.Cycle()
  local all, cur = MO.All(), MO.Cur()
  for i, k in ipairs(all) do if k == cur then MO.Pick(all[i % #all + 1], nil, true) return end end
end
-- My quests on / off: "Your log" and /qc unguided
-- under: what runs just for now goes on (a setting was changed)
function MO.Mine(on, quiet, under)
  if on then return Q.prefs.unguided == true and MO.Pick(MO.Cur(), quiet, under) or MO.Pick("mine", quiet, under) end
  if Q.prefs.unguided ~= true then return end
  local l = cfg().last
  MO.Pick(l and l ~= MO.Cur() and MO.Known(l) and not MO.Get(l, "unguided") and l or "steady", quiet, under)
end
function MO.Reset(key)
  local c = cfg()
  c.set[key] = nil
  if key == MO.Cur() then
    for _, k in ipairs(MO.KEYS) do Q.prefs[k] = came(key, k) end
    tell()
  else Q:Send("QC_MODE_CHANGED") end
end
-- a copy of a mode as it is now, under a name of yours; returns its key
function MO.MakeOwn(from, name)
  local c = cfg()
  if #c.own >= MO.OWN then return nil end
  c.no = c.no + 1
  local o = { key = "own" .. c.no, name = MO.Free(name), from = own(from) and own(from).from or from, base = {} }
  for _, k in ipairs(MO.KEYS) do o.base[k] = MO.Get(from, k) end
  c.own[#c.own + 1] = o
  Q:Send("QC_MODE_CHANGED")
  return o.key
end
-- a name nobody has yet
function MO.Free(name, but)
  name = type(name) == "string" and name:gsub("[|%c]", ""):match("^%s*(.-)%s*$") or ""
  if name == "" then name = L["My mode"] end
  local taken = {}
  for _, k in ipairs(MO.All()) do if k ~= but then taken[MO.Name(k):lower()] = true end end
  local n, out = 1, name
  while taken[out:lower()] do n = n + 1; out = name .. " " .. n end
  return out
end
function MO.Rename(key, name) local o = own(key); if o then o.name = MO.Free(name, key); Q:Send("QC_MODE_CHANGED") end end
function MO.Drop(key)
  local _, i = own(key)
  if not i then return end
  if MO.Cur() == key then MO.Pick(own(key).from, true) end
  if MO.Cur() == key then return end
  local c = cfg()
  table.remove(c.own, i)
  c.set[key] = nil
  if c.last == key then c.last = MO.Cur() ~= "mine" and MO.Cur() or "steady" end
  if MO.undo and MO.undo.from == key then MO.undo = nil end
  tell()
end
function MO.IsOwn(key) return own(key) ~= nil end

-- ------------------------------------------------------------------ just for now
-- what lies on top of the mode: { key, name (short, for the button), text (the line in the guide), leave (what the button says when there is
-- little room), fn = ends it }; nil: only the mode
function MO.Now()
  local c = Q.char
  if not c then return nil end
  if P.Paused() then return { key = "pause", name = L["Paused"], text = L["Route paused."], leave = "Go on", fn = function() P.SetPaused(false) end } end
  if P.Syncing() then return { key = "follow", name = L["Following"], text = L("Following %s", P.sync and P.sync.leader or "?"), leave = "My own route", fn = function() Q.Party.Stop() end } end
  local dm = Q.Dungeons and Q.Dungeons.ModeName()
  if dm then return { key = "dungeon", name = L["Dungeon"], text = dm, leave = "Leave", fn = Q.Dungeons.LeaveMode } end
  if Q.Farm and Q.Farm.On() then return { key = "farm", name = L["Farming"], text = Q.Farm.Strip().name, leave = "Stop", fn = Q.Farm.Stop, strip = true } end
  if Q.Grind and Q.Grind.On() then return { key = "grind", name = L["Grind"], text = L["Grind mode"], leave = "Stop", fn = function() Q.Grind.Stop() end } end
  if c.xmode then return { key = "secrets", name = L["Secrets"], text = Q.Secrets.ModeName(c.xmode), leave = "Stop", fn = function() Q.Secrets.Mode(nil) end } end
  if c.emode then return { key = "event", name = L["Event"], text = Q.Events.Name(c.emode), leave = "Stop", fn = function() Q.Events.Mode(nil) end } end
end
function MO.Back()
  local n = MO.Now()
  if not n then return end
  MO.ask = nil
  n.fn()
  if Q.Guide then Q.Guide:Refresh() end
end
-- what the button says, and on a narrow guide
-- (at 60 with goals picked there is no levelling left to name: the endgame plan)
function MO.Endgame() return not P.Unguided() and (Q.player and Q.player.level or 1) >= 60 and Q.End ~= nil and Q.End.On() end
function MO.Label() local n = MO.Now(); return n and n.name or MO.Endgame() and L["Endgame"] or MO.Name(), n end
function MO.Short(s)
  local out, n = "", 0
  for ch in tostring(s):gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    out, n = out .. ch, n + 1
    if n == 2 then break end
  end
  return out
end

-- it lasts over a log-out; the first time on another day it asks
local function day() return date and date("%Y-%m-%d") or "" end
function MO.Still()
  local n = MO.Now()
  if MO.ask and (not n or n.key ~= MO.ask) then MO.ask = nil end
  return MO.ask ~= nil and n or nil
end
function MO.StillYes()
  MO.ask = nil
  Q.char.nowDay = day()
  if Q.Guide then Q.Guide:Refresh() end
end
local function stamp()
  local n = MO.Now()
  Q.char.nowKey, Q.char.nowDay = n and n.key or nil, n and day() or nil
end
Q:On("QC_READY", function()
  if not Q.char.surveyDone then return end
  cfg()
  Q.After(4, function()
    local n = MO.Now()
    -- (your leader's route and a run you stand in explain themselves)
    if n and n.key ~= "follow" and not (n.key == "dungeon" and Q.RunGuide and Q.RunGuide.On()) and Q.char.nowKey == n.key and Q.char.nowDay and Q.char.nowDay ~= day() then
      MO.ask = n.key
      if Q.Guide then Q.Guide:Refresh() end
    elseif not n or Q.char.nowKey ~= n.key then stamp() end
  end)
end)
for _, e in ipairs({ "QC_PREFS_CHANGED", "QC_XMODE_CHANGED", "QC_EMODE_CHANGED", "QC_GMODE_CHANGED", "QC_DMODE_CHANGED", "QC_PLAN_UPDATED" }) do
  Q:On(e, function()
    if not Q.char or MO.ask then return end
    local n = MO.Now()
    if (n and n.key or nil) ~= Q.char.nowKey then stamp() end
  end)
end

-- ------------------------------------------------------------------ what a mode does, in words
-- { name, text } for each; compared with the one you play
local function elites(v) return v == "group" and L["Group quests too"] or v == "some" and L["Easy ones too"] or L["What you can do alone"] end
function MO.Rows(key)
  local function g(k) return MO.Get(key, k) end
  local ex = 0
  for k in pairs(EXTRA) do if g(k) then ex = ex + 1 end end
  local style = g("style")
  return {
    { L["Which quests"], g("unguided") and L["Those in your log"] or style == "speed" and L["Only what pays for the walk"] or style == "complete" and (g("allInZone") and L["All of them, zone by zone"] or L["All of them"]) or L["The slowest left out"] },
    { L["Walking for gear"], g("gear") == "route" and L["Short detours for upgrades"] or g("gear") == "onway" and L["Only on the way"] or L["No"] },
    { L["Elite quests"], elites(g("elite")) },
    { L["Dungeon quests"], g("dungeons") and L["Planned in"] or L["When you ask"] },
    { L["Books, secrets, pets, new places"], ex == 0 and L["Left out"] or ex == 4 and L["On your route"] or L["Some of them"] },
    { L["Grey quests"], g("gray") and L["Done too"] or L["Left out"] },
    { L["New quests"], g("unguided") and L["Never suggested"] or L["Picked up on the way"] },
  }
end

-- ------------------------------------------------------------------ the menu behind the button
local function icon(s) return "Interface\\Icons\\" .. s end
-- { key, name, text, can = it does something now, fn, on }
function MO.Choices()
  local out, now = {}, MO.Now()
  local function add(key, name, text, can, fn) out[#out + 1] = { key = key, name = L[name], text = text, can = can, fn = fn, on = now ~= nil and now.key == key } end
  add("dungeon", "Run a dungeon", L["Its quests, bosses and loot"], true, function() Q.Dungeons:Show() end)
  add("farm", "Farm or grind", L["Mobs, Reals or reputation"], true, function() Q.Hub.Show("farm") end)
  add("secrets", "Hunt for secrets", L["Pick one, or all of them"], true, function() Q.Secrets.Show() end)
  local EV, ev = Q.Events, nil
  for _, e in ipairs(EV.LIST) do if not ev and EV.Active(e.key) then ev = EV.Name(e.key) end end
  -- (quests of events without dates are there all year)
  if not ev and (EV.Counts().other or 0) > 0 then ev = EV.Name("other") end
  add("event", "Seasonal event", ev or L["None right now"], ev ~= nil, function(at) EV:Menu(at) end)
  local lead = Q.Party.LeaderName()
  add("follow", "Follow a friend", lead and L("%s leads your group", lead) or L["Needs a party leader"], lead ~= nil, function() Q.Party.Follow(lead) end)
  add("pause", "Pause", L["Nothing is routed"], not P.Syncing(), function() P.SetPaused(true) end)
  return out
end
local menu
local ROW, NOW = 40, 36
local function tip(self)
  GameTooltip:SetOwner(self, "ANCHOR_NONE")
  GameTooltip:ClearAllPoints()
  local l = menu:GetLeft()
  local right = type(l) == "number" and not Q.Secret(l) and l * (menu:GetEffectiveScale() or 1) > (UIParent:GetWidth() or 1600) * (UIParent:GetEffectiveScale() or 1) / 2
  if right then GameTooltip:SetPoint("TOPRIGHT", self, "TOPLEFT", -10, 0) else GameTooltip:SetPoint("TOPLEFT", self, "TOPRIGHT", 10, 0) end
  local a, g, t = T.c.accent, T.c.gold, T.c.text
  if self.mode then
    GameTooltip:AddLine(MO.Name(self.mode), a[1], a[2], a[3])
    local cur, mine = MO.Cur(), MO.Rows(self.mode)
    for i, r in ipairs(MO.Rows(cur)) do
      local new = mine[i]
      local c = new[2] ~= r[2] and g or t
      GameTooltip:AddDoubleLine(new[1], new[2], 0.75, 0.75, 0.75, c[1], c[2], c[3])
    end
    local n = MO.Changes(self.mode)
    if n > 0 then GameTooltip:AddLine(n == 1 and L["With 1 change of yours"] or L("With %d changes of yours", n), 0.7, 0.7, 0.7) end
    GameTooltip:AddLine(self.mode == cur and L["This is the one you play."] or L("Gold: different from %s.", MO.Name(cur)), 0.6, 0.6, 0.6, true)
  else
    GameTooltip:AddLine(self.name:GetText() or "", a[1], a[2], a[3])
    GameTooltip:AddLine(self.sub:GetText() or "", 1, 1, 1, true)
    GameTooltip:AddLine(L("%s waits underneath. One button brings it back.", MO.Name()), 0.7, 0.7, 0.7, true)
  end
  GameTooltip:Show()
end
local function row(i)
  local b = CreateFrame("Button", nil, menu)
  b.bg = T.RFill(b, T.c.bg2, 5)
  T.Border(b, T.c.line, 5)
  T.Glow(b, 0.06, 5)
  b.name = T.Text(b, 13, T.c.text); b.name:SetPoint("TOPLEFT", 10, -5); b.name:SetPoint("RIGHT", -8, 0); b.name:SetWordWrap(false)
  b.sub = T.Text(b, 10, T.c.dim); b.sub:SetPoint("BOTTOMLEFT", 10, 5); b.sub:SetPoint("RIGHT", -8, 0); b.sub:SetWordWrap(false)
  b.mode, b.fn = false, false
  b:SetScript("OnClick", function(s) GameTooltip:Hide(); if s.fn then menu:Hide(); s.fn(menu.anchor) end end)
  b:SetScript("OnEnter", tip)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  menu.rows[i] = b
  return b
end
local function look(b, on, can)
  local a, f = T.c.accent, T.c.bg2
  if on then b.bg:SetVertexColor(f[1] + a[1] * 0.14, f[2] + a[2] * 0.12, f[3] + a[3] * 0.1, 1) else b.bg:SetVertexColor(f[1], f[2], f[3], 0.95) end
  T.SetBorderColor(b, unpack(on and a or T.c.line))
  local c = can and T.c.text or T.c.dim
  b.name:SetTextColor(c[1], c[2], c[3])
end
function MO.Menu(anchor)
  if menu and menu:IsShown() and menu.anchor == anchor then menu:Hide() return end
  if not menu then
    menu = CreateFrame("Frame", "QuesticusModeMenu", UIParent)
    menu:SetFrameStrata("DIALOG")
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    T.RFill(menu, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.98 }, 6)
    T.Border(menu, T.c.line, 6)
    menu.rows, menu.anchor, menu.tune = {}, false, false
    menu.h1 = T.Text(menu, 11, T.c.dim); menu.h1:SetText(L["Mode"])
    menu.h2 = T.Text(menu, 11, T.c.dim); menu.h2:SetText(L["Just for now"])
    local away = 0
    menu:SetScript("OnUpdate", function(s, el)
      if s:IsMouseOver() or s.anchor and s.anchor:IsMouseOver() then away = 0 return end
      away = away + el
      if away > 1.5 or not s.anchor:IsVisible() then s:Hide() end
    end)
    menu:SetScript("OnShow", function() away = 0 end)
    if UISpecialFrames then table.insert(UISpecialFrames, "QuesticusModeMenu") end
    Q.T.OneMenu(_G["QuesticusModeMenu"])
  end
  menu.anchor = anchor
  local W = 300
  local y, n = 8, 0
  local cur, now = MO.Cur(), MO.Now()
  menu.h1:ClearAllPoints(); menu.h1:SetPoint("TOPLEFT", 10, -y); y = y + 18
  for _, k in ipairs(MO.All()) do
    n = n + 1
    local b = menu.rows[n] or row(n)
    b.mode, b.fn = k, function() MO.Pick(k) end
    b.name:SetText(MO.Name(k)); b.sub:SetText(MO.Text(k))
    look(b, not now and k == cur, true)
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", 8, -y); b:SetSize(W - 16, ROW - 4); b:Show()
    y = y + ROW
  end
  y = y + 6
  menu.h2:ClearAllPoints(); menu.h2:SetPoint("TOPLEFT", 10, -y); y = y + 18
  for i, c in ipairs(MO.Choices()) do
    n = n + 1
    local b = menu.rows[n] or row(n)
    b.mode, b.fn = false, c.can and c.fn or false
    b.name:SetText(c.name); b.sub:SetText(c.text)
    look(b, c.on, c.can)
    local left = i % 2 == 1
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", left and 8 or W / 2 + 2, -y); b:SetSize(W / 2 - 10, NOW - 2); b:Show()
    if not left then y = y + NOW + 2 end
  end
  for i = n + 1, #menu.rows do menu.rows[i]:Hide() end
  local t = menu.tune
  if not t then
    t = T.Button(menu, "Tune your modes", 120, 22); menu.tune = t
    t:SetScript("OnClick", function() GameTooltip:Hide(); menu:Hide(); if Q.Hub then Q.Hub.Show("mode") end end)
  end
  t:ClearAllPoints(); t:SetPoint("TOPLEFT", 8, -y - 4); t:SetWidth(W - 16)
  menu:SetSize(W, y + 34)
  T.Scale(menu, min(1.5, Q.db.guide.scale or 1))
  menu:ClearAllPoints()
  menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -3)
  menu:Show()
  if menu.Raise then menu:Raise() end
end
function MO.MenuFrame() return menu end
for _, e in ipairs({ "QC_LOOK", "QC_MODE_CHANGED" }) do Q:On(e, function() if menu and menu:IsShown() then menu:Hide() end end) end
-- for a menu that is a list of buttons (the tucked guide, the dungeon window): { text, tip, fn, sel }
function MO.Items(out)
  local cur, now = MO.Cur(), MO.Now()
  if now then out[#out + 1] = { L("Back to %s", MO.Name()), now.text, MO.Back } end
  for _, k in ipairs(MO.All()) do out[#out + 1] = { L("Mode: %s", MO.Name(k)), MO.Text(k), function() MO.Pick(k) end, sel = not now and k == cur } end
  return out
end

-- ------------------------------------------------------------------ a key, a command
local CMD = "QUESTICUS_MODE"
_G["BINDING_NAME_" .. CMD] = "Next mode"
Q:On("PLAYER_LOGIN", function() _G["BINDING_NAME_" .. CMD] = L["Next mode"] end)
function Questicus_Mode() if Q.char and Q.char.surveyDone then MO.Cycle() end end
-- the mode a word means: its name in your language or in English, or the start of it
function MO.Find(word)
  word = tostring(word or ""):lower():match("^%s*(.-)%s*$")
  if word == "" then return nil end
  local start
  for _, k in ipairs(MO.All()) do
    for _, n in ipairs({ k, MO.Name(k), BY[k] and BY[k][2] or MO.Name(k) }) do
      n = n:lower()
      if n == word then return k end
      if n:sub(1, #word) == word then start = start or k end
    end
  end
  return start
end
Q:Command("mode", "how your route picks quests: /qc mode fast, steady, everything, my quests or one of your own; next = the next one", function(arg)
  if not Q.char.surveyDone then return end
  local w = type(arg) == "string" and arg:match("^%s*(.-)%s*$") or ""
  if w == "" then if Q.Hub then Q.Hub.Show("mode") end return end
  if w:lower() == "next" then MO.Cycle() return end
  if w:lower() == "back" then MO.Back() return end
  local k = MO.Find(w)
  if k then MO.Pick(k) return end
  local names = {}
  for i, m in ipairs(MO.All()) do names[i] = MO.Name(m) end
  Q:Print(L("No mode called \"%s\". There are: %s.", w, table.concat(names, ", ")))
end)
