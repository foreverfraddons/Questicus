-- How you play: Guide me (Questicus plans the route, by the profile you made) or My quests (only what you pick up yourself). User 2026-12-27: "Its just
-- guided and unguided", "the fast steady and everything modes go completely ... the different modes were cause the addon to act wildly against
-- itself". So there is one set of settings, Q.prefs, and nothing lies underneath it: which quests, in which order, what is done for you. The page:
-- HubMode.lua. Under a name, for more characters: Profiles.lua. What runs just for now (a dungeon, a farm, an event) lies on top, as before.
local Q = Questicus
local L = Q.L
local P, QS, T = Q.Planner, Q.Quests, Q.T
local min = math.min
local MO = {}
Q.Modes = MO

-- the settings of the route
MO.KEYS = { "style", "order", "levelRange", "levelBelow", "gray", "breadcrumbs", "repeatable", "rep", "elite", "dungeons", "gear", "collectibles", "escort",
  "cooking", "profQuests", "seasonal", "pvp", "explore", "books", "secrets", "companions", "classQuests", "forever", "legacy" }
MO.LIST = {
  { "guide", "Guide me", "Questicus plans your route, by the profile you made." },
  { "mine", "My quests", "Only what you pick up yourself. Questicus helps you finish it." },
}
local BY = {}
for _, m in ipairs(MO.LIST) do BY[m[1]] = m end

-- ------------------------------------------------------------------ from before: Fast, Steady, Everything, modes of your own
-- (what they were; only to read what a character had)
local EXTRA = { "explore", "books", "secrets", "companions" }
local WAS = { style = "balanced", levelRange = 2, levelBelow = 0, gray = false, breadcrumbs = "useful", allInZone = false, stayInZone = true, repeatable = false, rep = false,
  elite = "solo", dungeons = false, gear = "route", collectibles = false, escort = true, cooking = true, profQuests = false, seasonal = false, pvp = false, explore = false,
  books = false, secrets = false, companions = false, classQuests = true, forever = true, legacy = true }
local function over(from, o) local t = {}; for k, v in pairs(from) do t[k] = v end for k, v in pairs(o) do t[k] = v end return t end
local OLD = {
  fast = over(WAS, { style = "speed", levelRange = 3, elite = "some", gear = "onway", escort = false, cooking = false }),
  steady = WAS,
  all = over(WAS, { style = "complete", gray = true, breadcrumbs = "all", allInZone = true, repeatable = true, rep = true, elite = "some", dungeons = true, collectibles = true,
    profQuests = true, seasonal = true, pvp = true, explore = true, books = true, secrets = true, companions = true }),
}
local OLDNAME = { fast = "Fast", steady = "Steady", all = "Everything" }
-- settings of an older version as they are kept now; the same table, changed. Each one works as it did
function MO.Convert(p)
  if p.allInZone == nil and p.stayInZone == nil and p.style ~= "custom" and p.xp == nil and p.gold == nil then return p end
  local all = p.style == "complete"
  for _, k in ipairs(EXTRA) do if p[k] == nil then p[k] = all end end
  -- (Completionist took the grey ones along, and finished a zone first)
  if all then p.gray = true end
  p.order = (p.allInZone == true or all and p.stayInZone ~= false) and "zone" or "best"
  if p.style ~= "speed" and not all then p.style = "balanced" end
  p.allInZone, p.stayInZone, p.xp, p.gold = nil, nil, nil, nil
  return p
end
-- a character of an older version: its settings, and the modes it had changed or made: { { name, settings }, ... }. Each of those becomes a profile
-- (Profiles.lua); nothing somebody set up is lost
function MO.Settle(c, p)
  local m, kept = c.modes, {}
  if type(m) == "table" then
    local set, own = type(m.set) == "table" and m.set or {}, {}
    for _, o in ipairs(type(m.own) == "table" and m.own or {}) do if type(o) == "table" and o.key then own[o.key] = o end end
    local function what(key)
      local o = own[key]
      return over(o and type(o.base) == "table" and over(WAS, o.base) or OLD[o and o.from or key] or WAS, type(set[key]) == "table" and set[key] or {})
    end
    local cur = m.cur
    -- (My quests: the settings beneath are those it goes back to. A mode of its own could be for the log alone too: that one is played as it is)
    if cur == "mine" or p.unguided == true and not own[cur] then
      cur = m.last ~= m.cur and (OLD[m.last] or own[m.last]) and m.last or "steady"
      for k, v in pairs(what(cur)) do if k ~= "unguided" then p[k] = v end end
    end
    for _, key in ipairs({ "fast", "steady", "all" }) do
      local n = 0
      -- (class quests and the two kinds of zones were switched off everywhere at once: a change of the mode's own only where it differs from now)
      for k, v in pairs(type(set[key]) == "table" and set[key] or {}) do
        local all = k == "classQuests" or k == "forever" or k == "legacy"
        if v ~= OLD[key][k] and k ~= "xp" and k ~= "gold" and k ~= "unguided" and (not all or v ~= p[k]) then n = n + 1 end
      end
      if key ~= cur and n > 0 then kept[#kept + 1] = { L[OLDNAME[key]], MO.Convert(what(key)) } end
    end
    for _, o in ipairs(type(m.own) == "table" and m.own or {}) do if type(o) == "table" and o.key and o.key ~= cur then kept[#kept + 1] = { tostring(o.name or ""), MO.Convert(what(o.key)) } end end
    c.modes = nil
    for _, k in ipairs(kept) do k[2].unguided = nil end
  end
  MO.Convert(p)
  return kept
end

-- ------------------------------------------------------------------ which one
function MO.Known(key) return BY[key] ~= nil end
function MO.Cur() return Q.prefs and Q.prefs.unguided == true and "mine" or "guide" end
function MO.Name(key) return L[(BY[key or MO.Cur()] or BY.guide)[2]] end
function MO.Text(key) return L[(BY[key or MO.Cur()] or BY.guide)[3]] end
function MO.All() return { "guide", "mine" } end
-- a setting was changed: the route is worked out anew
function MO.Tell()
  QS.cache = {}
  Q:Send("QC_PREFS_CHANGED")
  Q:Send("QC_MODE_CHANGED")
  if Q.Guide then Q.Guide:Refresh() end
  if Q.Tuck then Q.Tuck.Soon() end
end
function MO.Set(k, v) Q.prefs[k] = v; MO.Tell() end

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
  if key ~= was then Q.prefs.unguided = key == "mine" end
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
  MO.Tell()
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
  if on then return MO.Pick("mine", quiet, under) end
  if Q.prefs.unguided == true then MO.Pick("guide", quiet, under) end
end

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
  local a = T.c.accent
  if self.mode then
    GameTooltip:AddLine(MO.Name(self.mode), a[1], a[2], a[3])
    GameTooltip:AddLine(MO.Text(self.mode), 1, 1, 1, true)
    if self.mode == MO.Cur() then GameTooltip:AddLine(L["This is the one you play."], 0.7, 0.7, 0.7, true) end
  elseif self.prof then
    GameTooltip:AddLine(self.name:GetText() or "", a[1], a[2], a[3])
    GameTooltip:AddLine(self.prof == true and L["This character plays it."] or L["Click: this character plays it. What it has now stays in its own profile."], 1, 1, 1, true)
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
  b.mode, b.prof, b.fn = false, false, false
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
-- the profiles to pick from, the one you play first; none while there is only one. The page has all of them
MO.SHOWN = 6
function MO.Profiles()
  local PF, out = Q.Profiles, {}
  local cur = PF and PF.Cur()
  if not cur or #PF.List() < 2 then return out end
  out[1] = { p = cur, on = true, text = L["You play it"] }
  for _, p in ipairs(PF.List()) do if p ~= cur and #out < MO.SHOWN then out[#out + 1] = { p = p, on = false, text = PF.UsedBy(p, 1) } end end
  return out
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
    menu.h3 = T.Text(menu, 11, T.c.dim); menu.h3:SetText(L["Profile"])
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
    b.mode, b.prof, b.fn = k, false, function() MO.Pick(k) end
    b.name:SetText(MO.Name(k)); b.sub:SetText(MO.Text(k))
    look(b, not now and k == cur, true)
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", 8, -y); b:SetSize(W - 16, ROW - 4); b:Show()
    y = y + ROW
  end
  -- (whose settings: more than one to pick from)
  local list = MO.Profiles()
  menu.h3:SetShown(#list > 0)
  if #list > 0 then
    y = y + 6
    menu.h3:ClearAllPoints(); menu.h3:SetPoint("TOPLEFT", 10, -y); y = y + 18
    for i, p in ipairs(list) do
      n = n + 1
      local b = menu.rows[n] or row(n)
      b.mode, b.prof, b.fn = false, p.on or p.p.id, not p.on and function() Q.Profiles.Use(p.p.id) end or false
      b.name:SetText(p.p.name); b.sub:SetText(p.text)
      look(b, p.on, true)
      local left = i % 2 == 1
      b:ClearAllPoints(); b:SetPoint("TOPLEFT", left and 8 or W / 2 + 2, -y); b:SetSize(W / 2 - 10, NOW - 2); b:Show()
      if not left or i == #list then y = y + NOW + 2 end
    end
  end
  y = y + 6
  menu.h2:ClearAllPoints(); menu.h2:SetPoint("TOPLEFT", 10, -y); y = y + 18
  for i, c in ipairs(MO.Choices()) do
    n = n + 1
    local b = menu.rows[n] or row(n)
    b.mode, b.prof, b.fn = false, false, c.can and c.fn or false
    b.name:SetText(c.name); b.sub:SetText(c.text)
    look(b, c.on, c.can)
    local left = i % 2 == 1
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", left and 8 or W / 2 + 2, -y); b:SetSize(W / 2 - 10, NOW - 2); b:Show()
    if not left then y = y + NOW + 2 end
  end
  for i = n + 1, #menu.rows do menu.rows[i]:Hide() end
  local t = menu.tune
  if not t then
    t = T.Button(menu, "Your guide", 120, 22); menu.tune = t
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
  for _, p in ipairs(MO.Profiles()) do out[#out + 1] = { L("Profile: %s", p.p.name), p.text, function() if not p.on then Q.Profiles.Use(p.p.id) end end, sel = p.on } end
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
  for _, m in ipairs(MO.LIST) do
    for _, n in ipairs({ m[1], L[m[2]]:lower(), m[2]:lower() }) do
      if n == word then return m[1] end
      if n:sub(1, #word) == word then start = start or m[1] end
    end
  end
  return start
end
Q:Command("mode", "/qc mode guide = Questicus plans your route, /qc mode my quests = only what you pick up yourself, /qc mode next = the other one", function(arg)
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
