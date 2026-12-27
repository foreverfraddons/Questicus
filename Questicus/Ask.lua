-- The questions as you play (Setup.lua has them): what makes each one come, the card beside the game's window, the small one under the guide, and
-- when it keeps quiet. Never in a fight, on a flight, in a dungeon (except the dungeon's own), in a film or while you type; one at a time, five
-- minutes between two; what can't be asked now waits behind a number on the guide. Nothing changes until you click.
local Q = Questicus
local L = Q.L
local T, P, G, QS, D = Q.T, Q.Planner, Q.Gear, Q.Quests, Q.Data
local SU, GD = Q.Setup, Q.Guide
local A = {}
Q.Ask = A
local max, min = math.max, math.min

A.GAP = 300                              -- seconds between two questions
local wait = {}                          -- keys that wait, oldest first
local last = -1e9
local card, badge
local function now() return GetTime and GetTime() or 0 end
local function level() return Q.player and Q.player.level or 1 end

-- ------------------------------------------------------------------ may it ask?
-- is this question still open?
function A.Open(key)
  local e, c = SU.BY[key], SU.Cfg()
  if not e or not e.moment or c.ans[key] or c.never[key] or (c.later[key] or 0) >= 2 then return false end
  local o = SU.Often()
  return o ~= "none" and (o ~= "big" or e.size == "C")
end
local function here() return Q.ready and D:Ready() and not Q.off and Q.char and Q.char.surveyDone and Q.prefs and not (Q.CollectOnly and Q.CollectOnly()) and not (Q.First and Q.First.Busy()) end
-- a bad moment
function A.Busy(key)
  if InCombatLockdown and InCombatLockdown() then return true end
  if UnitAffectingCombat and UnitAffectingCombat("player") then return true end
  if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return true end
  if Q.OnTaxi() then return true end
  if key ~= "run" and IsInInstance and IsInInstance() then return true end
  if not UIParent:IsShown() or CinematicFrame and CinematicFrame:IsShown() or MovieFrame and MovieFrame:IsShown() then return true end
  local kb = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
  return kb ~= nil
end
-- does it still make sense? (it may have waited for days; what depends on where you stand doesn't wait at all)
local STILL = {
  keys55 = function() return level() >= 55 and level() < 60 and not Q.End.Has("keys") end,
  end60 = function() return level() >= 60 and #Q.End.List() == 0 end,
  set2 = function()
    local q = Q.End.Set2()
    local it = level() >= 58 and q and not Q.End.Has("set2") and not QS.done[q[1]] and not QS.log[q[1]] and Q.End.Bracers()
    return it and Q.GearGuide.Have(it) and true or false
  end,
  raid = function() return not Q.End.Has("keys") and not QS.done[6502] and not QS.done[6602] and not Q.GearGuide.Have(16309) end,
  reals = function() return not Q.End.Has("reals") and Q.Farm.Have() > 0 end,
  daily = function() return Q.prefs.todayMenu == nil end,
  -- (how you play, Habits.lua: the mode was changed by hand meanwhile)
  h_skip = function() return not P.Unguided() and SU.Read("P", "style") ~= "speed" end,
  h_extra = function() return not P.Unguided() and SU.Read("P", "style") ~= "complete" end,
  h_gear = function() return SU.Read("P", "gear") == "route" end,
  h_own = function() return not P.Unguided() end,
  h_group = function() return Q.Habits.Together() and SU.Read("P", "elite") ~= "group" end,
}
local HERE = { raid = true, quarter = true, h_camp = true }
function A.Fits(key) return A.Open(key) and (not STILL[key] or STILL[key]() and true or false) end
local function drop(key) for i = #wait, 1, -1 do if wait[i] == key then table.remove(wait, i) end end end
function A.Waiting() for i = #wait, 1, -1 do if not A.Fits(wait[i]) then table.remove(wait, i) end end return #wait end
function A.Clear() for i = #wait, 1, -1 do wait[i] = nil end; if card then card:Hide() end; A.Badge() end

-- ------------------------------------------------------------------ the card
local W = 320
local function side(b)
  b.bg = T.RFill(b, T.c.bg2, 5)
  T.Border(b, T.c.line, 5)
  T.Glow(b, 0.07, 5)
end
local function build()
  card = CreateFrame("Frame", "QuesticusAsk", UIParent)
  card:Hide()
  card:SetFrameStrata("DIALOG")
  card:SetClampedToScreen(true)
  card:EnableMouse(true)
  T.RFill(card, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.98 }, 6)
  T.Border(card, T.c.accent, 6)
  card.key, card.host, card.game = false, false, false
  card.q = T.Text(card, 14, T.c.gold); card.q:SetWordWrap(true)
  card.t = T.Text(card, 12, T.c.text); card.t:SetWordWrap(true)
  card.b = {}
  card.later = T.Button(card, "Not now", 80, 20)
  card.later.tip = "It comes back once more. After that it stays the way it is; the Setup page has it."
  card.later:SetScript("OnClick", function() GameTooltip:Hide(); A.Later() end)
  card.never = T.Button(card, "Never ask this", 110, 20)
  card.never:SetScript("OnClick", function() GameTooltip:Hide(); A.Never() end)
  card.often = T.Button(card, "Fewer questions", 110, 20)
  card.often.tip = "Only the big ones from now on. Once more: none at all. The Setup page has them all."
  card.often:SetScript("OnClick", function() GameTooltip:Hide(); A.Fewer() end)
  local acc = 0
  card:SetScript("OnUpdate", function(s, el)
    acc = acc + el
    if acc < 0.3 then return end
    acc = 0
    -- (the window it belongs to closed, or a fight began: it waits for another time)
    -- (closed without an answer: a "Not now")
    local gone = s.game and not (s.host and s.host:IsVisible())
    if gone and Q.OnTaxi() then A.Later()               -- (flown off without an answer)
    elseif A.Busy(s.key) and (gone or not (GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus())) then A.Put(s.key); s:Hide()
    elseif gone then A.Later() end
  end)
  card:SetScript("OnHide", function(s) if s:IsShown() then return end if s.key then last = now() end s.key = false end)
  A.card = card
end
local function high(fs, w) fs:SetWidth(w); local h = fs:GetStringHeight(); return type(h) == "number" and not Q.Secret(h) and max(12, h) or 28 end
local function answer(i)
  local b = card.b[i]
  if b then return b end
  b = CreateFrame("Button", nil, card)
  side(b)
  b.name = T.Text(b, 13, T.c.text); b.name:SetWordWrap(false)
  b.sub = T.Text(b, 10, T.c.dim); b.sub:SetWordWrap(false)
  b:SetScript("OnEnter", function(s) T.SetBorderColor(s, unpack(T.c.accent)) end)
  b:SetScript("OnLeave", function(s) T.SetBorderColor(s, unpack(T.c.line)) end)
  card.b[i] = b
  return b
end
-- is there room for the card at x, top: no other window lies there
local PANELS = { "CharacterFrame", "ProfessionsFrame", "TradeSkillFrame", "PlayerSpellsFrame", "SpellBookFrame", "PlayerTalentFrame", "FriendsFrame", "WorldMapFrame", "QuestFrame", "GossipFrame", "MerchantFrame",
  "TaxiFrame", "FlightMapFrame", "BankFrame", "AuctionHouseFrame", "MailFrame", "TradeFrame", "LootFrame", "PVEFrame", "CollectionsJournal", "ContainerFrameCombinedBags", "ContainerFrame1", "ContainerFrame2",
  "ContainerFrame3", "ContainerFrame4", "ContainerFrame5", "ContainerFrame6", "QuesticusHub", "QuesticusVendorTip", "AltOrdersVendorTip", "QuesticusEscortConfirm", "QuesticusRewardConfirm" }
local function free(host, x, top)
  local cs = card:GetEffectiveScale() or 1
  local w, h = card:GetWidth() or W, card:GetHeight() or 200
  for _, n in ipairs(PANELS) do
    local f = _G[n]
    if type(f) == "table" and f ~= host and f.IsVisible and not (f.IsForbidden and f:IsForbidden()) and f:IsVisible() then
      local l, r, t, b = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
      local ok = true
      for _, v in ipairs({ l or false, r or false, t or false, b or false }) do if type(v) ~= "number" or Q.Secret(v) then ok = false end end
      if ok then
        local s = (f:GetEffectiveScale() or 1) / cs
        if l * s < x + w and r * s > x and b * s < top and t * s > top - h then return false end
      end
    end
  end
  return true
end
-- beside a window of the game: right of it, else left. Never over it, nor over another one
local function place(host)
  local l, r, t = host:GetLeft(), host:GetRight(), host:GetTop()
  for _, v in ipairs({ l or false, r or false, t or false }) do if type(v) ~= "number" or Q.Secret(v) then return false end end
  local s = (host:GetEffectiveScale() or 1) / (card:GetEffectiveScale() or 1)
  local sw = (UIParent:GetWidth() or 1600) * (UIParent:GetEffectiveScale() or 1) / (card:GetEffectiveScale() or 1)
  local w = card:GetWidth() or W
  if r * s + 8 + w <= sw and free(host, r * s + 8, t * s) then card:ClearAllPoints(); card:SetPoint("TOPLEFT", host, "TOPRIGHT", 8, 0) return true end
  if l * s - 8 - w >= 0 and free(host, l * s - 8 - w, t * s) then card:ClearAllPoints(); card:SetPoint("TOPRIGHT", host, "TOPLEFT", -8, 0) return true end
  return false
end
-- the small one: along the guide's lower edge, or its upper one
local function under(g)
  local b, l = g:GetBottom(), g:GetLeft()
  if type(b) ~= "number" or type(l) ~= "number" or Q.Secret(b) or Q.Secret(l) then return false end
  local s = (g:GetEffectiveScale() or 1) / (card:GetEffectiveScale() or 1)
  local h, t = card:GetHeight(), g:GetTop()
  if b * s - h - 8 >= 0 and free(g, l * s, b * s - 6) then card:ClearAllPoints(); card:SetPoint("TOPLEFT", g, "BOTTOMLEFT", 0, -6) return true end
  if type(t) ~= "number" or Q.Secret(t) then return false end
  local sh = (UIParent:GetHeight() or 900) * (UIParent:GetEffectiveScale() or 1) / (card:GetEffectiveScale() or 1)
  if t * s + 6 + h <= sh and free(g, l * s, t * s + 6 + h) then card:ClearAllPoints(); card:SetPoint("BOTTOMLEFT", g, "TOPLEFT", 0, 6) return true end
  return false
end
local function draw(key)
  local e = SU.BY[key]
  local small = e.size == "L"
  local pad, y = 12, 12
  card.q:ClearAllPoints(); card.q:SetPoint("TOPLEFT", pad, -y); card.q:SetText(L[e.question]); y = y + high(card.q, W - 2 * pad) + 6
  card.t:ClearAllPoints(); card.t:SetPoint("TOPLEFT", pad, -y); card.t:SetText(L[e.text]); y = y + high(card.t, W - 2 * pad) + 10
  local list = {}
  for i, a in ipairs(SU.Answers(e)) do if not a.when or a.when() then list[#list + 1] = { a[1], a[2], i } end end
  local two = small and #list == 2
  for i, a in ipairs(list) do
    local b = answer(i)
    local sub = a[2] ~= "" and not small
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", pad + (two and i == 2 and (W - 2 * pad) / 2 + 3 or 0), -y)
    b:SetSize(two and (W - 2 * pad) / 2 - 3 or W - 2 * pad, sub and 38 or 26)
    b.name:ClearAllPoints(); b.name:SetPoint("TOPLEFT", 10, sub and -5 or -6); b.name:SetPoint("RIGHT", -8, 0); b.name:SetText(L[a[1]])
    b.sub:ClearAllPoints(); b.sub:SetPoint("BOTTOMLEFT", 10, 5); b.sub:SetPoint("RIGHT", -8, 0); b.sub:SetText(L[a[2]]); b.sub:SetShown(sub)
    b:SetScript("OnClick", function() local k = card.key; card:Hide(); drop(k); SU.Answer(k, a[3], true); A.Badge() end)
    b:Show()
    if not (two and i == 1) then y = y + (sub and 42 or 30) end
  end
  for i = #list + 1, #card.b do card.b[i]:Hide() end
  local x = pad
  for _, b in ipairs({ card.later, card.never, card.often }) do GD.Snug(b, 56); b:ClearAllPoints(); b:SetPoint("TOPLEFT", x, -y - 4); x = x + b:GetWidth() + 5 end
  card:SetSize(max(W, x + pad - 5), y + 34)
end
-- puts it there, or says it can't now
local function show(key, host)
  if not card then build() end
  if card:IsShown() then return false end
  local e = SU.BY[key]
  T.Scale(card, min(1.4, Q.db.guide.scale or 1))
  draw(key)
  local g = GD.Frame()
  g = g and g:IsVisible() and g or Q.Tuck.On() and Q.Tuck.Chip() or nil
  local ok
  if host then ok = host:IsVisible() and place(host)
  elseif g then ok = e.size == "C" and place(g) or under(g) or place(g) end
  if not ok then return false end
  card.key, card.host, card.game = key, host or false, host ~= nil
  -- (beside the tucked-away guide: over its quick look, which stands in the same place)
  local up = not host and g ~= nil and g == Q.Tuck.Chip()
  card:SetFrameStrata(up and Q.Tuck.LAYER or "DIALOG")
  if up then card:SetFrameLevel(100) end
  card:Show()
  if card.Raise then card:Raise() end
  last = now()
  return true
end

-- ------------------------------------------------------------------ asking
function A.Put(key) if HERE[key] then drop(key) elseif A.Fits(key) then drop(key); wait[#wait + 1] = key; A.Badge() end end
-- the moment is here. host: the game's window it belongs to
function A.Moment(key, host)
  if not here() or not A.Open(key) or level() < SU.BY[key].level then return end
  if card and card:IsShown() then if card.key ~= key then A.Put(key) end return end
  -- (Questicus' own "Start escort" and "Take it" stand there)
  local own = host and (_G.QuesticusEscortConfirm and _G.QuesticusEscortConfirm:IsVisible() or _G.QuesticusRewardConfirm and _G.QuesticusRewardConfirm:IsVisible())
  if own or A.Busy(key) or now() - last < A.GAP or not show(key, host) then A.Put(key) return end
  drop(key)
  A.Badge()
end
-- the number was clicked: the oldest that waits
function A.Next()
  if not here() or A.Waiting() == 0 or A.Busy(wait[1]) or card and card:IsShown() then return end
  local k = wait[1]
  if show(k) then drop(k) end
  A.Badge()
end
function A.Later()
  local c, k = SU.Cfg(), card.key
  if not k then return end
  c.later[k] = (c.later[k] or 0) + 1
  card:Hide(); drop(k); A.Badge(); Q:Send("QC_SETUP")
end
function A.Never()
  local k = card.key
  if not k then return end
  SU.Cfg().never[k] = true
  card:Hide(); drop(k); A.Badge(); Q:Send("QC_SETUP")
end
function A.Fewer()
  local v = SU.Often() == "all" and "big" or "none"
  SU.SetOften(v)
  card:Hide()
  Q:Print(v == "big" and L["Only the big questions from now on. All of them are on the Setup page (/qc setup)."] or L["No more questions. All of them are on the Setup page (/qc setup)."])
  A.Badge()
end

-- how many wait: a small number on the guide's corner
function A.Badge()
  local f = GD.Frame()
  local n = here() and A.Waiting() or 0
  if n == 0 or not f then if badge then badge:Hide() end return end
  if not badge then
    badge = CreateFrame("Button", nil, f)
    badge:SetSize(20, 20)
    badge:SetPoint("CENTER", f, "TOPLEFT", 3, -3)
    badge:SetFrameLevel((f:GetFrameLevel() or 1) + 30)
    local d = badge:CreateTexture(nil, "ARTWORK"); d:SetAllPoints(); d:SetTexture(Q.MEDIA .. "disc")
    d:SetVertexColor(T.c.gold[1], T.c.gold[2], T.c.gold[3], 1); T.Skin(d, T.c.gold)
    badge.n = T.Text(badge, 12, { 0.08, 0.06, 0.04 }); badge.n:SetPoint("CENTER", 0, 0); badge.n:SetJustifyH("CENTER")
    badge:SetScript("OnClick", function() GameTooltip:Hide(); A.Next() end)
    badge:SetScript("OnEnter", function(s)
      GameTooltip:SetOwner(s, "ANCHOR_TOP")
      GameTooltip:AddLine(L("Questions that wait: %d", A.Waiting()), 1, 0.82, 0)
      GameTooltip:AddLine(L["Click: answer them now, out of a fight and outside a dungeon."], 1, 1, 1, true)
      GameTooltip:Show()
    end)
    badge:SetScript("OnLeave", function() GameTooltip:Hide() end)
    A.badge = badge
  end
  badge.n:SetText(n)
  badge:Show()
end
Q:On("QC_SETUP", A.Badge)

-- ------------------------------------------------------------------ the moments
-- (nothing is worked out for a question that is closed)
local function frame(...) for _, n in ipairs({ ... }) do local f = _G[n]; if type(f) == "table" and f.IsVisible and not (f.IsForbidden and f:IsForbidden()) and f:IsVisible() then return f end end end
local function count(key) local n = SU.Cfg().n; n[key] = (n[key] or 0) + 1; return n[key] end
local function on(ev, fn, sec) Q:On(ev, function(...) if here() then if sec then local a, b = ...; Q.After(sec, function() if here() then fn(a, b) end end) else fn(...) end end end) end

-- a quest by hand: taken or handed in while Questicus doesn't do it
on("QUEST_ACCEPTED", function() if A.Open("clicks") and not Q.prefs.autoAccept then count("hand") end end)
local function questWindow()
  local id = GetQuestID and GetQuestID()
  if type(id) ~= "number" or Q.Secret(id) or id == 0 then return end
  local f = frame("QuestFrame")
  if not f then return end
  local info, kind = QS:Info(id), P.Kind(id)
  if info and info.elite and A.Open("elite") then return A.Moment("elite", f) end
  if kind == "escort" then return A.Moment("escort", f) end
  if kind == "pvp" then return A.Moment("pvp", f) end
  if kind == "cooking" or kind == "recipe" then return A.Moment("craft", f) end
  local x = D:QuestExtra(id)
  if x and type(x[13]) == "number" and x[13] % 2 == 1 then return A.Moment("repeats", f) end
  if not Q.prefs.autoAccept and (SU.Cfg().n.hand or 0) >= 2 then A.Moment("clicks", f) end
end
on("QUEST_DETAIL", questWindow, 0.2)
on("QUEST_COMPLETE", function()
  local f = frame("QuestFrame")
  if f and not G.SpecPicked() and #(G.ROLES[Q.player.class] or {}) > 1 and (GetNumQuestChoices and GetNumQuestChoices() or 0) > 1 then A.Moment("spec", f) end
end, 0.2)
on("MERCHANT_SHOW", function()
  local f = frame("MerchantFrame")
  if not f or not (A.Open("gear") or A.Open("pets")) then return end
  for i = 1, min(60, GetMerchantNumItems and GetMerchantNumItems() or 0) do
    local link = GetMerchantItemLink and GetMerchantItemLink(i)
    if type(link) == "string" and not Q.Secret(link) then
      local class, sub
      if C_Item and C_Item.GetItemInfoInstant then local ok, _, _, _, _, _, c, s = pcall(C_Item.GetItemInfoInstant, link); if ok then class, sub = c, s end end
      local id = tonumber(link:match("item:(%d+)"))
      if class == 15 and sub == 2 and A.Open("pets") and not (id and Q.Secrets.Owned(id)) then return A.Moment("pets", f) end
      if (class == 2 or class == 4) and A.Open("gear") then
        local ok, up = pcall(G.Upgrade, G, link)
        if ok and type(up) == "number" and up > 0 then return A.Moment("gear", f) end
      end
    end
  end
end, 0.6)
on("TAXIMAP_OPENED", function() local f = frame("FlightMapFrame", "TaxiFrame"); if f then A.Moment("fly", f) end end, 0.3)
on("CONFIRM_BINDER", function() A.Moment("hearth", frame("GossipFrame")) end, 0.2)
on("TRADE_SKILL_SHOW", function()
  if not A.Open("prof") then return end
  local f = frame("ProfessionsFrame", "TradeSkillFrame")
  local info = C_TradeSkillUI and C_TradeSkillUI.GetBaseProfessionInfo and C_TradeSkillUI.GetBaseProfessionInfo()
  local id = type(info) == "table" and info.professionID
  if f and type(id) == "number" and not Q.Secret(id) and Q.ProfGuide.Has and Q.ProfGuide.Has(id) then SU.line = id; A.Moment("prof", f) end
end, 0.5)
on("PLAYER_TARGET_CHANGED", function()
  if not A.Open("rares") or not UnitClassification then return end
  local c = UnitClassification("target")
  if not Q.Secret(c) and (c == "rare" or c == "rareelite") then A.Moment("rares") end
end)
on("UI_INFO_MESSAGE", function(_, msg)
  if not A.Open("explore") or type(msg) ~= "string" or Q.Secret(msg) then return end
  local p = type(ERR_ZONE_EXPLORED_XP) == "string" and ERR_ZONE_EXPLORED_XP:match("^[^%%]+")
  if p and #p > 3 and msg:sub(1, #p) == p then A.Moment("explore") end
end)
on("MODIFIER_STATE_CHANGED", function(key, down)
  if A.Open("score") and (key == "LSHIFT" or key == "RSHIFT") and down == 1 and ShoppingTooltip1 and ShoppingTooltip1:IsVisible() and count("compare") >= 3 then A.Moment("score") end
end, 0.1)
on("PLAYER_REGEN_ENABLED", function()
  local f = GD.Frame()
  if A.Open("fight") and f and f:IsVisible() and count("fight") >= 5 then A.Moment("fight") end
end, 2)
on("BAG_UPDATE_DELAYED", function()
  if not A.Open("books") or Q.Books.Wanted() then return end
  Q.Throttle("askbooks", 5, function() if here() and A.Open("books") and Q.Books.AnyCarried() then A.Moment("books") end end)
end)
-- your class set's bracers, your first Real: once your bags have settled
on("BAG_UPDATE_DELAYED", function()
  if level() < 55 or not (A.Open("set2") or A.Open("reals")) then return end
  Q.Throttle("askend", 6, function()
    if not here() then return end
    if A.Fits("set2") then return A.Moment("set2") end
    if A.Fits("reals") then A.Moment("reals") end
  end)
end)
-- a quartermaster with something for your spec
on("MERCHANT_SHOW", function()
  local f = frame("MerchantFrame")
  if not f or level() < 55 or not A.Open("quarter") or not G.SpecPicked() then return end
  local guid = UnitGUID and UnitGUID("npc")
  local id = type(guid) == "string" and not Q.Secret(guid) and tonumber(guid:match("%-(%d+)%-%x+$"))
  if not id then return end
  for _, b in ipairs(Q.Farm.RepList()) do
    if b.top > 0 and Q.Farm.ToGo(b.fac, b.need) > 0 then
      for _, n in ipairs((D.db.repnpc and D.db.repnpc[b.fac] or {}).q or {}) do if n == id then SU.fac, SU.stand = b.fac, b.need; return A.Moment("quarter", f) end end
    end
  end
end, 1)
-- a new piece without an enchant
on("PLAYER_EQUIPMENT_CHANGED", function(inv)
  if level() < 60 or type(inv) ~= "number" or Q.Secret(inv) then return end
  if Q.prefs.enchHint == true then Q.End.TellEnchant(inv)
  elseif A.Open("enchant") and Q.End.Enchant(inv) then A.Moment("enchant") end
end, 3)
-- a secret you can do, close by
local function secrets()
  if not A.Open("secrets") or Q.WantExtra("secrets") then return end
  local me = D:PlayerPos()
  if not me then return end
  for _, e in ipairs(Q.Secrets.LIST) do
    if e.key ~= "books" and not Q.Secrets.EntryDone(e) and Q.Secrets.Can(e) then
      local ok, _, task, i = pcall(Q.Secrets.Next, e)
      local pt = ok and task and i and Q.Secrets.StepPoint(e, i) or nil
      if pt and pt.i == me.i and (D.Dist(me, pt) or 1e9) < 400 then return A.Moment("secrets") end
    end
  end
end
-- the last quests of a zone: at most three steps here, the rest elsewhere
local function zone()
  if not A.Open("zone") or P.Unguided() or P.Idle() or SU.Read("P", "allInZone") then return end
  local me, near = D:PlayerPos(), 0
  if not me or #(P.steps or {}) < 8 then return end
  for _, s in ipairs(P.steps) do
    local pt = s.point
    if pt then
      if pt.i ~= me.i or D.Dist(me, pt) > 4000 then break end
      near = near + 1
      if near > 3 then return end
    end
  end
  if near > 0 then A.Moment("zone") end
end
-- you stand before a raid
local function before(area)
  local me = D:PlayerPos()
  if not me then return false end
  for _, p in ipairs(D:Entrance(area) or {}) do if p.i == me.i and (D.Dist(me, p) or 1e9) < 120 then return true end end
  return false
end
-- what isn't tied to a window: looked at now and then, never in a fight
function A.Look()
  if not here() or A.Busy() then return end
  if A.Open("holiday") and not Q.prefs.seasonal and not Q.char.emode then
    if SU.Event() then return A.Moment("holiday") end
  end
  -- (the endgame)
  if level() >= 60 then
    if A.Fits("end60") then return A.Moment("end60") end
    if A.Fits("raid") and before(2159) then return A.Moment("raid") end
  elseif A.Fits("keys55") then return A.Moment("keys55") end
  if A.Open("gather") and Q.Gather and Q.Gather.Can() and not Q.Gather.On() then
    local have = QS.Skills()
    if have and (have[182] or have[186]) then return A.Moment("gather") end
  end
  if A.Open("dungeon") and SU.Read("P", "dungeons") ~= true then
    for _, e in ipairs(Q.Dungeons:List()) do if not e.raid and e.lo and level() >= e.lo and level() <= (e.hi or 60) and e.quests and #e.quests > 0 then return A.Moment("dungeon") end end
  end
  zone()
  secrets()
end
local clock = Q.Worker()
local acc = 0
clock:SetScript("OnUpdate", function(_, el)
  acc = acc + el
  if acc < 60 then return end
  acc = 0
  if here() and SU.Often() ~= "none" then A.Look() end
end)
on("PLAYER_ENTERING_WORLD", function()
  if Q.RunGuide.inst and A.Open("run") then A.Moment("run") end
  -- (your second day at 60)
  if level() >= 60 then
    local d = date and date("%Y-%m-%d") or ""
    if Q.char.sixty == nil then Q.char.sixty = d elseif Q.char.sixty ~= d and A.Fits("daily") then A.Moment("daily") end
  end
  A.Badge()
end, 4)
Q:On("PLAYER_LEVEL_UP", function(lv) if tonumber(Q.Secret(lv) and 0 or lv) == 60 and Q.char and Q.char.sixty == nil then Q.char.sixty = date and date("%Y-%m-%d") or "" end end)
if WorldMapFrame and WorldMapFrame.HookScript then
  WorldMapFrame:HookScript("OnShow", function() if here() and A.Open("map") then Q.After(0.4, function() if WorldMapFrame:IsVisible() then A.Moment("map", WorldMapFrame) end end) end end)
end
-- the guide's own: called by Guide.lua and Hub.lua
function A.Closed() if here() and A.Open("tuck") then Q.After(0.6, function() if Q.Tuck.On() then A.Moment("tuck") end end) end end
function A.Moved() if here() and A.Open("lock") and not Q.db.guide.locked and count("moved") >= 3 then A.Moment("lock") end end
function A.Icon() if here() and A.Open("bar") then Q.After(0.8, function() A.Moment("bar") end) end end
