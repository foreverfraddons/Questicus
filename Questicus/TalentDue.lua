-- "Level 28: 1 talent point" (the design TalentDue; user 2026-12-30: "Include the levelup window but make it option for users"): after a level, once the fight is
-- over, a small window with the next point of the build you follow and why. It asks once a level, never in combat, in a flight or while you type, and
-- learns nothing without a click. Off with the switch in it, on the Talents page or in the options.
local Q = Questicus
local L = Q.L
local T = Q.T
local TL = Q.Talents
local TU = {}
Q.TalentDue = TU
local max, min = math.max, math.min
local W, MOST = 400, 6
local win
local function now() return GetTime and GetTime() or 0 end
local function level() return Q.player.level or 1 end
function TU.On() return Q.prefs ~= nil and Q.prefs.talentAsk ~= false end
local function text(p, size, c, just) local f = T.Text(p, size, c); f:SetJustifyH(just or "LEFT"); return f end
local function high(f) local h = f:GetStringHeight(); return type(h) == "number" and not Q.Secret(h) and max(12, h) or 28 end
local draw
local function newRow()
  local r = CreateFrame("Frame", nil, win)
  r:SetWidth(W - 32)
  T.RFill(r, T.c.bg2, 5); T.Border(r, T.c.line, 5)
  r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(34, 34); r.icon:SetPoint("TOPLEFT", 9, -9)
  r.name = text(r, 14, T.c.gold); r.name:SetPoint("TOPLEFT", 53, -9); r.name:SetWidth(W - 32 - 53 - 84); r.name:SetWordWrap(false)
  r.of = text(r, 12, T.c.dim, "RIGHT"); r.of:SetPoint("TOPRIGHT", -10, -10); r.of:SetWidth(74)
  r.why = text(r, 12, T.c.text); r.why:SetPoint("TOPLEFT", 53, -28); r.why:SetWidth(W - 32 - 53 - 12); r.why:SetWordWrap(true)
  r:EnableMouse(true)
  r:SetScript("OnEnter", function(s) if s.spell then pcall(function() GameTooltip:SetOwner(s, "ANCHOR_RIGHT"); GameTooltip:SetSpellByID(s.spell); GameTooltip:Show() end) end end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return r
end
local function make()
  win = CreateFrame("Frame", "QuesticusTalentDue", UIParent)
  win:Hide()
  win:SetFrameStrata("DIALOG"); win:SetFrameLevel(140)
  win:SetSize(W, 200); win:SetPoint("CENTER", 0, 120)
  win:SetClampedToScreen(true); win:EnableMouse(true); win:SetMovable(true); win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", function(s) s:StartMoving() end)
  win:SetScript("OnDragStop", function(s) s:StopMovingOrSizing() end)
  T.RFill(win, T.c.bg, 8); T.Border(win, T.c.accent, 8, 1)
  win.head = text(win, 16, T.c.accent); win.head:SetPoint("TOPLEFT", 16, -14); win.head:SetWidth(W - 32); win.head:SetWordWrap(true)
  win.note = text(win, 12, T.c.dim); win.note:SetWidth(W - 32); win.note:SetWordWrap(true)
  win.off = T.Button(win, L["Don't ask after a level"], 170, 18); win.off:SetPoint("BOTTOMLEFT", 16, 10)
  win.off:SetScript("OnClick", function()
    Q.prefs.talentAsk = false
    win:Hide()
    Q:Print(L["No more questions about talent points. The switch is on the Character page, under Talents."])
    if Q.Hub then Q.Hub.Soon() end
  end)
  win.rows, win.keys = {}, {}
  win.ready, win.said = 0, false
  win.yes = T.Button(win, "", 140, 30); win.yes:SetPoint("BOTTOMLEFT", 16, 36)
  T.SetBorderColor(win.yes, T.c.accent[1], T.c.accent[2], T.c.accent[3], 1)
  win.yes:HookScript("OnLeave", function(b) T.SetBorderColor(b, T.c.accent[1], T.c.accent[2], T.c.accent[3], 1) end)
  win.show = T.Button(win, L["Show the trees"], 122, 30); win.show:SetPoint("BOTTOMLEFT", 162, 36)
  win.no = T.Button(win, L["Later"], W - 32 - 274, 30); win.no:SetPoint("BOTTOMRIGHT", -16, 36)
  win.yes:SetScript("OnClick", function()
    -- (it opens on its own: a click meant for something else counts for nothing)
    if now() < win.ready then return end
    -- (exactly what stands there: the game may have changed since)
    local keys = TL.Next()
    if table.concat(keys) ~= table.concat(win.keys) then TU.Look() return end
    local n, why = TL.Take(keys)
    if n then win:Hide() else win.said = why or false; draw() end
  end)
  win.show:SetScript("OnClick", function() if now() < win.ready then return end win:Hide(); local s, m = TL.Followed(); Q.TalentPage.Open(s, m) end)
  win.no:SetScript("OnClick", function() win:Hide() end)
  local acc = 0
  win:SetScript("OnUpdate", function(s, el)
    acc = acc + el
    if acc < 0.3 then return end
    acc = 0
    -- (a fight began: it comes back after it)
    if InCombatLockdown and InCombatLockdown() then Q.char.talentAsked = nil; s:Hide() end
  end)
  if UISpecialFrames then table.insert(UISpecialFrames, "QuesticusTalentDue") end
end
function draw()
  local keys, road, lost, b, spec, mode = TL.Next()
  if not b or #keys == 0 then win:Hide() return end
  local tr, r = TL.Tree(Q.player.class), TL.Now() or {}
  -- (something else than a moment ago: a click on its way counts for nothing)
  if table.concat(keys) ~= table.concat(win.keys) then win.ready, win.said = now() + 0.6, false end
  win.keys = keys
  Q.char.talentAsked = level()
  win.head:SetText(#keys == 1 and L("Level %d: 1 talent point", level()) or L("Level %d: %d talent points", level(), #keys))
  local y = 14 + high(win.head) + 9
  local l = {}
  for i = 1, #keys do l[i] = road[i] end
  local runs = Q.TalentPage.Runs(l)
  for i = 1, max(#runs, #win.rows) do
    local u = i <= MOST and runs[i]
    if u then
      local e = tr.by[u.key]
      local f = win.rows[i] or newRow()
      win.rows[i] = f
      local n, icon, spell = TL.Look(e, u.rank)
      f.spell = spell
      T.Pic(f.icon, icon or "Interface\\Icons\\INV_Misc_QuestionMark", 34, true)
      f.name:SetText(n); f.of:SetText(e.max == 1 and L["new"] or L("%d of %d", u.rank, e.max))
      local why = mode == "road" and TL.Why(Q.player.class, spec, u.key) or TL.Words(e, u.rank) or ""
      f.why:SetText(why)
      local h = max(52, 28 + high(f.why) + 9)
      f:SetHeight(h); f:ClearAllPoints(); f:SetPoint("TOPLEFT", 16, -y); f:Show()
      y = y + h + 5
    elseif win.rows[i] then win.rows[i]:Hide() end
  end
  local words = {}
  if win.said then words[1] = win.said end
  if #runs > MOST then words[#words + 1] = L("and %d more", #runs - MOST) .. "." end
  local stray = TL.Stray(b.order, r)
  if stray > 0 then
    words[#words + 1] = L("%d of your points are not in this build. They stay, the plan goes on with the rest.", stray)
    if #lost > 0 then
      local n = {}
      for i, q in ipairs(lost) do if i > 3 then n[#n + 1] = L("and %d more", #lost - 3) break end n[#n + 1] = (TL.Look(tr.by[q[1]], 1)) end
      words[#words + 1] = L("No points left for: %s.", table.concat(n, ", "))
    end
  end
  win.note:SetShown(#words > 0)
  local c = win.said and T.c.bad or T.c.dim
  win.note:SetTextColor(c[1], c[2], c[3])
  if #words > 0 then win.note:SetText(table.concat(words, " ")); win.note:ClearAllPoints(); win.note:SetPoint("TOPLEFT", 16, -(y + 3)); y = y + 3 + high(win.note) + 4 end
  win.yes:SetText(#keys == 1 and L["Put it in"] or L("Put all %d in", #keys))
  win:SetHeight(y + 76)
  T.Scale(win, min(1.4, max(1, Q.db.guide.scale or 1)))
end
function TU.Win() return win ~= nil and win:IsShown() and win or nil end
function TU.Look()
  if win and win:IsShown() then if TU.On() then draw() else win:Hide() end return end
  if not TU.On() or not Q.char or not Q.prefs or Q.char.talentAsked == level() or level() < 10 or not Q.Data:Ready() then return end
  -- (somewhere to fly, fight, or type first; another question on the screen: this one waits)
  if Q.Ask.Busy("talent") or QuesticusAsk and QuesticusAsk:IsShown() or QuesticusWelcome and QuesticusWelcome:IsShown() or QuesticusBankAsk and QuesticusBankAsk:IsShown()
    or QuesticusClassQuest and QuesticusClassQuest:IsShown() then return end
  -- (the game's own talent window or the Talents page is open: you're at it already)
  if Q.Hub and Q.Hub.Shown("char") and Q.Hub.St("char").tab == "talents" or PlayerSpellsFrame and PlayerSpellsFrame:IsShown() or PlayerTalentFrame and PlayerTalentFrame:IsShown() then return end
  local keys, _, _, b = TL.Next()
  -- (a build made for other trees than today's: only on its page, with a word about it)
  if #keys == 0 or b.old or not TL.Ready() then return end
  if not win then make() end
  Q.char.talentAsked = level()
  win.said, win.ready = false, now() + 0.6
  win:Show()
  draw()
end
local function soon(sec) return function() Q.Throttle("talent-due", sec, TU.Look) end end
Q:On("PLAYER_LEVEL_UP", soon(3)); Q:On("PLAYER_REGEN_ENABLED", soon(2)); Q:On("PLAYER_ENTERING_WORLD", soon(12)); Q:On("PLAYER_CONTROL_GAINED", soon(3)); Q:On("PLAYER_UNGHOST", soon(4))
Q:On("QC_TALENTS", soon(1)); Q:On("QC_READY", soon(6))
