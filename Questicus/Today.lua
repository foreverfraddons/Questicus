-- Questicus at level 60: "What would you like to do today?" in the guide, where the route usually is (user 2026-12-22: "On
-- 60 characters its should show a what would you like to do today menu within the planner where the route usually is").
-- Nothing is routed until you choose: gear up (the endgame list, GearGuide.lua), farm or grind (Grind.lua), a dungeon, the
-- quests that are left (the normal route, for the rest of the day), professions, secrets. Something you picked - a quest or
-- item from the endgame list, a dungeon, grind mode - is all the route does; when it ends the menu is back. The guide's
-- Menu button brings it back sooner.
local Q = Questicus
local L = Q.L
local T = Q.T
local P = Q.Planner
local TD = {}
Q.Today = TD

TD.LEVEL = 60
-- is this a character the menu is for?
function TD.Level()
  return Q.player ~= nil and (Q.player.level or 1) >= TD.LEVEL and Q.prefs ~= nil and Q.prefs.todayMenu ~= false
end
-- the menu was asked for with Stop: at every level (user 2026-12-24: "Add a Stop button at the bottom that bring you back to the what do you
-- want to do menu within the route planner")
local function asked() return Q.char ~= nil and Q.char.today == "menu" end
-- something is running that the route follows
local function busy()
  local c = Q.char
  return c.dmode or c.emode or c.xmode or c.gmode or c.focus or c.farm or (Q.RunGuide ~= nil and Q.RunGuide.On() ~= nil)
end
-- the menu is what the guide shows now (and nothing is routed)
function TD.On()
  if not (Q.char and Q.char.surveyDone and (TD.Level() or asked())) then return false end
  return not (Q.char.today == "quests" or busy() or P.Paused() or P.Syncing() or (Q.Party and Q.Party.helpFocus))
end
-- only what you picked: at 60, with a focus and not "Quests", the route is that quest and what it needs, nothing else
function TD.OnlyFocus()
  return Q.char ~= nil and Q.char.focus ~= nil and Q.char.today ~= "quests" and (TD.Level() or asked()) and not P.Syncing()
    and not (Q.char.dmode or Q.char.emode or Q.char.xmode)
end
-- a party member's quest you help with (Party.lua) and nothing chosen yourself: only that
function TD.OnlyHelp()
  return Q.Party ~= nil and Q.Party.helpFocus ~= nil and Q.char.today ~= "quests" and (TD.Level() or asked()) and not busy() and not P.Syncing()
end

local function rebuild()
  if P.ModeChanged then P:ModeChanged() end
  if Q.Guide then Q.Guide:Refresh() end
end
-- back to the menu: whatever runs ends. later: the caller has the route made anew
function TD.Menu(later)
  local c = Q.char
  local dm = c.dmode
  if c.gmode and Q.Grind then Q.Grind.Stop(nil, later) end
  c.today, c.todayDate, c.focus, c.emode, c.xmode, c.paused, c.farm = nil, nil, nil, nil, nil, nil, nil
  if dm and later then c.dmode, c.dwing = nil, nil; Q:Send("QC_DMODE_CHANGED") elseif dm then P:DungeonMode(nil) end
  if Q.RunGuide then Q.RunGuide.Quit() end
  wipe(P.prefer)
  Q:Send("QC_XMODE_CHANGED", nil)
  if not later then rebuild() end
  if Q.Tracker and Q.Tracker.Refresh then Q.Tracker:Refresh() end
end
local function day() return date and date("%Y-%m-%d") or "" end
-- the Stop button: whatever runs ends, and the menu asks what's next
function TD.CanStop() return Q.char ~= nil and Q.char.surveyDone and not P.Syncing() and not TD.On() and not (Q.CollectOnly and Q.CollectOnly()) and true or false end
function TD.Stop()
  if P.Syncing() then Q:Print(L("You follow %s's route - stop following first (/qc sync).", P.sync.leader or "?")); return end
  -- (a party member's quest you help with ends too, and they are told)
  if Q.Party and Q.Party.helpFocus then Q.Party.EndHelp(true) end
  if Q.RunGuide then Q.RunGuide.Quit(true) end
  TD.Menu()
  Q.char.today, Q.char.todayDate = "menu", day()
  if Q.Arrow then Q.Arrow.Pressed(true) end
  rebuild()
end
-- "Your log" was on: the whole route again
local function wholeRoute() if Q.char.logOnly then Q.char.logOnly = nil; Q.Modes.Mine(false, true) end end
-- below 60: the normal route, whatever ran before
function TD.Normal() wholeRoute(); TD.Menu() end
function TD.Quests()
  TD.Menu()
  Q.char.today, Q.char.todayDate = "quests", day()
  rebuild()
end

-- only the quests in your log, whatever ran before; false: the whole route again
function TD.LogOnly() return Q.prefs ~= nil and not P.Paused() and Q.prefs.unguided == true and not busy() and (Q.char.today == "quests" or not TD.Level() and not asked()) end
function TD.YourLog(on)
  if P.Syncing() then return end
  -- (the mode My quests on / off - Modes.lua. Switched on by this button: "Do quests" ends it)
  local was = Q.Modes.Cur()
  if on then TD.Menu(true) end
  Q.Modes.Mine(on)
  if on and Q.Modes.Cur() == was then rebuild() end
  Q.char.logOnly = on and true or nil
end

local function best()
  local p = Q.GearGuide and not Q.GearLevel.On() and Q.GearGuide.Progress()
  if Q.GearLevel.On() then return Q.Gear.SpecPicked() and L["Your next best pieces, slot by slot"] or L["Pick your spec: the best gear for your level, slot by slot"] end
  if not p then return L["Pick your spec and get your list: gear, enchants, quests and keys"] end
  return L("Ready for raids: %d%% - %d of %d done", p.pct, p.done, p.total)
end
local function inLog()
  local n = 0
  for _ in pairs(Q.Quests and Q.Quests.log or {}) do n = n + 1 end
  return L("%d quests in your log, and the ones you haven't done yet", n)
end
TD.CHOICES = {
  { key = "end", least = 55, title = "Your endgame plan", icon = "Interface\\Icons\\INV_Misc_Note_02", sub = function() return Q.End.Line() end, fn = function() Q.Hub.Show("end") end },
  { key = "gear", title = "Gear up", icon = "Interface\\Icons\\INV_Chest_Plate16", sub = best, fn = function() Q.GearGuide.Page("plan"); Q.GearGuide.Show() end },
  { key = "grind", title = "Farm or grind", icon = Q.MEDIA .. "p_farm", sub = "Mobs for gold, cloth and skins: the best loops",
    fn = function() Q.Grind.Show() end },
  { key = "reals", least = 55, title = "Farm Reals", icon = "Interface\\Icons\\INV_Misc_Coin_16", sub = function()
      return L("%d Reals so far, %d left today: rings, cloaks, belts, trinkets", Q.Farm.Have(), (Q.Farm.LeftToday()))
    end, fn = function() Q.Farm.Show("reals") end },
  { key = "rep", title = "Farm reputation", icon = "Interface\\Icons\\INV_Misc_Ribbon_01", sub = "Any of them, step by step. The ones with gear for you first", fn = function() Q.Farm.Show("rep") end },
  { key = "dungeon", title = "Run a dungeon", icon = Q.MEDIA .. "p_portal", sub = "Bosses, loot and quests of every dungeon",
    fn = function() Q.Dungeons:Show() end },
  { key = "quests", title = "Do quests", icon = "Interface\\GossipFrame\\AvailableQuestIcon", sub = inLog, fn = function()
      wholeRoute()
      TD.Quests()
    end },
  { key = "prof", title = "Level a profession", icon = "Interface\\Icons\\Trade_BlackSmithing", sub = "Step by step to 300, fast or cheap",
    fn = function() Q.ProfGuide.Show(nil, nil, true) end },
  { key = "secrets", title = "Hunt for secrets", icon = "Interface\\Icons\\INV_Misc_Book_11", sub = "Hidden quests, bags, pets and toys",
    fn = function() Q.Secrets.Show() end },
}

-- ------------------------------------------------------------------ in the guide window
local menu
local ROW = 38
local function build(frame)
  menu = CreateFrame("Frame", nil, frame)
  menu:SetPoint("TOPLEFT", 8, -34)
  menu:SetPoint("TOPRIGHT", -8, -34)
  menu.head = T.Text(menu, 13, T.c.gold)
  menu.head:SetPoint("TOPLEFT", 4, -4)
  menu.head:SetPoint("TOPRIGHT", -4, -4)
  menu.head:SetWordWrap(false)
  menu.rows = {}
  for i, c in ipairs(TD.CHOICES) do
    local r = CreateFrame("Button", nil, menu)
    r:SetHeight(ROW - 4)
    r:SetPoint("TOPLEFT", 0, -26 - (i - 1) * ROW)
    r:SetPoint("TOPRIGHT", 0, -26 - (i - 1) * ROW)
    T.RFill(r, { T.c.bg2[1], T.c.bg2[2], T.c.bg2[3], 0.95 }, 6)
    r.hl = T.Glow(r, 0.07)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(24, 24)
    r.icon:SetPoint("LEFT", 8, 0)
    T.Pic(r.icon, c.icon, 24)
    r.name = T.Text(r, 13, T.c.text)
    r.name:SetPoint("TOPLEFT", 42, -4)
    r.name:SetPoint("TOPRIGHT", -6, -4)
    r.name:SetWordWrap(false)
    r.sub = T.Text(r, 10, T.c.dim)
    r.sub:SetPoint("BOTTOMLEFT", 42, 4)
    r.sub:SetPoint("BOTTOMRIGHT", -6, 4)
    r.sub:SetWordWrap(false)
    r:SetScript("OnClick", function() GameTooltip:Hide(); c.fn() end)
    -- (a narrow window cuts the line short: the whole of it on the mouse)
    r:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:AddLine(L[c.title], 1, 1, 1)
      GameTooltip:AddLine(self.sub:GetText() or "", 0.8, 0.8, 0.8, true)
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    menu.rows[i] = r
  end
  menu:SetHeight(26 + #TD.CHOICES * ROW)
end
TD.Frame = function() return menu end
-- draws the menu in the guide (true) or takes it away (false); returns its height while shown
function TD.Draw(frame, on, top)
  if not on then
    if menu then menu:Hide() end
    return nil
  end
  if not menu then build(frame) end
  menu:SetPoint("TOPLEFT", 8, -(top or 34)); menu:SetPoint("TOPRIGHT", -8, -(top or 34))
  menu.head:SetText(L["What would you like to do today?"])
  local n = 0
  for i, c in ipairs(TD.CHOICES) do
    local r = menu.rows[i]
    -- (nothing for you yet: left out)
    local fits = (Q.player.level or 1) >= (c.least or 0)
    r:SetShown(fits)
    if fits then
      r:SetPoint("TOPLEFT", 0, -26 - n * ROW); r:SetPoint("TOPRIGHT", 0, -26 - n * ROW)
      n = n + 1
    end
    r.name:SetText(L[c.title])
    r.sub:SetText(type(c.sub) == "function" and c.sub() or L[c.sub])
  end
  menu:SetHeight(26 + n * ROW)
  menu:Show()
  return menu:GetHeight()
end

-- ------------------------------------------------------------------ the Menu button next to the name, at every level
local drop
local function entries()
  local lv = Q.player.level or 1
  local out = {}
  local function add(e) out[#out + 1] = e end
  -- (the way out of dungeon mode: first of all)
  if Q.Dungeons.ModeName() then add({ title = "Leave dungeon mode", icon = "Interface\\Icons\\Spell_Shadow_SacrificialShield", on = true, fn = Q.Dungeons.LeaveMode }) end
  add({ head = "What to do" })
  for _, c in ipairs(TD.CHOICES) do
    if c.key == "quests" then
      if TD.Level() then add({ title = c.title, icon = c.icon, fn = c.fn, on = Q.char.today == "quests" and not busy() })
      elseif busy() or asked() then add({ title = "Back to your normal route", icon = c.icon, fn = TD.Normal }) end
    elseif lv >= (c.least or 0) then
      local on = c.key == "grind" and Q.char.gmode or c.key == "dungeon" and Q.char.dmode or c.key == "secrets" and Q.char.xmode
        or Q.char.farm and Q.char.farm.kind == c.key
      add({ title = c.title, icon = c.icon, fn = c.fn, on = on and true or nil })
    end
  end
  add({ title = "Seasonal events", icon = "Interface\\Icons\\INV_Misc_Gift_01", on = Q.char.emode and true or nil, fn = function() Q.Events:Menu(drop.anchor) end })
  add({ title = "Zones", icon = "Interface\\Icons\\INV_Misc_Map_01", fn = function() Q.Zones:Show() end })
  add({ head = "Your route" })
  if not P.Syncing() then add({ title = "What would you like to do today?", icon = "Interface\\Icons\\INV_Misc_PocketWatch_01", fn = TD.Stop }) end
  -- (in a dungeon the run goes on)
  if not P.Syncing() and not (Q.RunWindow and Q.RunWindow.On()) then
    add({ title = TD.LogOnly() and "All quests" or "Your log", icon = "Interface\\Icons\\INV_Misc_Book_09", fn = function() TD.YourLog(not TD.LogOnly()) end })
  end
  add({ title = P.Paused() and "Go on" or "Pause", icon = "Interface\\Icons\\Spell_Nature_TimeStop", fn = function() P.SetPaused(not P.Paused()) end })
  add({ title = "Clean up quest log", icon = "Interface\\Icons\\INV_Misc_Broom_01", fn = function() Q.Cleanup:Show() end })
  add({ head = "Settings" })
  add({ title = "Setup", icon = "Interface\\Icons\\INV_Misc_Note_01", fn = function() Q.Hub.Show("setup") end })
  add({ title = "Options", icon = "Interface\\Icons\\INV_Misc_Gear_01", fn = function() if Q.ShowOptions then Q:ShowOptions() end end })
  add({ title = Q.Guide.IconsOn() and "Hide the icons up here" or "Show the icons up here", icon = "Interface\\Icons\\INV_Misc_Eye_01",
    fn = function() Q.db.guide.icons = not Q.Guide.IconsOn(); Q.Guide:Refresh() end })
  return out
end
TD.Entries = entries
function TD.Dropdown(anchor)
  if drop and drop:IsShown() then drop:Hide(); return end
  if not drop then
    drop = CreateFrame("Frame", "QuesticusMainMenu", UIParent)
    drop:SetFrameStrata("DIALOG")
    drop:SetClampedToScreen(true)
    drop:EnableMouse(true)
    T.RFill(drop, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.98 }, 6)
    T.Border(drop, T.c.line, 6)
    drop.rows = {}
    local away = 0
    drop:SetScript("OnUpdate", function(self, el)
      if self:IsMouseOver() or (self.anchor and self.anchor:IsMouseOver()) then away = 0 return end
      away = away + el
      if away > 1.5 then self:Hide() end
    end)
    drop:SetScript("OnShow", function() away = 0 end)
    if UISpecialFrames then table.insert(UISpecialFrames, "QuesticusMainMenu") end
    Q.T.OneMenu(_G["QuesticusMainMenu"])
  end
  drop.anchor = anchor
  local list, y, w = entries(), 6, 150
  for i, e in ipairs(list) do
    local r = drop.rows[i]
    if not r then
      r = CreateFrame("Button", nil, drop)
      r.hl = T.Glow(r, 0.08)
      r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(16, 16); r.icon:SetPoint("LEFT", 6, 0)
      r.text = T.Text(r, 12, T.c.text); r.text:SetWordWrap(false)
      drop.rows[i] = r
    end
    local h = e.head and 20 or 22
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", 6, -y); r:SetPoint("TOPRIGHT", -6, -y); r:SetHeight(h)
    r.icon:SetShown(e.icon ~= nil); if e.icon then T.Pic(r.icon, e.icon, 16) end
    r.text:ClearAllPoints(); r.text:SetPoint("LEFT", e.head and 4 or 28, 0)
    r.text:SetText(L[e.head or e.title])
    local c = e.head and T.c.dim or e.on and T.c.gold or T.c.text
    r.text:SetTextColor(c[1], c[2], c[3])
    r:EnableMouse(e.fn ~= nil)
    r:SetScript("OnClick", function() drop:Hide(); if e.fn then e.fn() end end)
    r:Show()
    w = math.max(w, (r.text:GetStringWidth() or 100) + (e.head and 24 or 48))
    y = y + h
  end
  for i = #list + 1, #drop.rows do drop.rows[i]:Hide() end
  drop:SetSize(w, y + 6)
  drop:ClearAllPoints()
  drop:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
  drop:Show()
  if drop.Raise then drop:Raise() end
end

-- gear, bags or quests changed: the percentage in the guide follows (Progress counts it again)
for _, ev in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "QC_QUESTS_CHANGED", "BAG_UPDATE_DELAYED" }) do
  Q:On(ev, function()
    if Q.char and TD.Level() then Q.Throttle("todaypct", 4, function() if Q.Guide and not (InCombatLockdown and InCombatLockdown()) then Q.Guide:Refresh() end end) end
  end)
end
-- "quests" holds for the day: tomorrow the menu asks again
Q:On("QC_READY", function()
  if Q.char.today and Q.char.todayDate ~= day() then Q.char.today, Q.char.todayDate, Q.char.halted = nil, nil, nil end
end)
-- reaching 60: the menu takes the route's place
Q:On("PLAYER_LEVEL_UP", function() Q.After(2, function() if TD.On() then rebuild() end end) end)
Q:Command("today", "back to the menu - what would you like to do today?", function()
  TD.Stop()
  if P.Syncing() then return end
  if Q.Guide and Q.Guide.Frame and not (Q.Guide.Frame() and Q.Guide.Frame():IsShown()) then Q:ToggleGuide() end
end)
