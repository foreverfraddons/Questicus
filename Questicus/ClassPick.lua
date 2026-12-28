-- "A class quest is available now!" (user 2026-12-28: "have something popup saying a class quest is available now! Show what you get from completing it,
-- ask if they want to drop what they are doing and do it now, do it right after the current quest or add it into the route later when its convenient")
-- The card comes once for each class quest that opens; the steps after it follow what you said. Closed without an answer the route weighs it itself.
--   Q.char.classPick = { [quest] = { k = "now" | "next" | "near" | "seen" | "never", lv = your level then, after = quest (k = "next"), on = that one was in your log } }
--   "never": skipped for good. Not on the route again, not even when you take it by hand (My quests shows it, and the class page leads you on your word)
local Q = Questicus
local L = Q.L
local T, P, QS, D, K, AT, HB, GD = Q.T, Q.Planner, Q.Quests, Q.Data, Q.T.Kit, Q.Attune, Q.Hub, Q.Guide
local CQ = {}
Q.ClassPick = CQ
local max, floor = math.max, math.floor

-- ------------------------------------------------------------------ what you said
local function store() if type(Q.char.classPick) ~= "table" then Q.char.classPick = {} end return Q.char.classPick end
local memo = {}
local KINDS = { now = true, next = true, near = true, seen = true, never = true }
local function row(id)
  local r = Q.char and type(Q.char.classPick) == "table" and Q.char.classPick[id]
  return type(r) == "table" and KINDS[r.k] and (r.lv == nil or type(r.lv) == "number") and r or nil
end
-- [quest] = the chain it's in ({ ids, set, min, title ... }, Attune.lua)
local byId, byFrom
local function chain(id)
  local all = AT.ClassChains()
  if byFrom ~= all then
    byId, byFrom = {}, all
    for _, c in ipairs(all) do for _, q in ipairs(c.ids) do byId[q] = c end end
  end
  return byId[id]
end
-- does this quest of the chain come after that one?
local function follows(c, id, first, depth)
  if id == first then return true end
  if (depth or 0) > 20 then return false end
  for _, b in ipairs(c.set[id] or {}) do if follows(c, b, first, (depth or 0) + 1) then return true end end
  return false
end
-- (one answer counts for the whole chain, as far as your level went then: a step that opens levels later is a new question. A second way into the
-- same chain - the Horde warriors' in the Barrens and the one in the Undercity - isn't asked about again, but nobody is sent there for it: "seen")
local SEEN, NEVER = { k = "seen" }, { k = "never" }
function CQ.Row(id)
  if not (Q.char and type(Q.char.classPick) == "table" and next(Q.char.classPick)) then return nil end
  if memo[id] ~= nil then return memo[id] or nil end
  local r = row(id)
  local c = not r and chain(id)
  if c then
    local need = (D:Quest(id) or {})[3] or 1
    local from
    for _, q in ipairs(c.ids) do
      local o = row(q)
      if o and need <= (o.lv or 60) then
        -- (what was said last in the chain counts: a step you gave up after the first one you said yes to)
        if follows(c, id, q) then if not from or follows(c, q, from) then r, from = o, q end
        elseif not from then r = (o.k == "never" or r == NEVER) and NEVER or SEEN end
      end
    end
  end
  memo[id] = r or false
  return r
end
-- what goes for it in this (planned) state: "now", "wait" (after the quest you're on), "near" or nil. st: a planner's state
function CQ.Of(id, st)
  if Q.prefs.classQuests == false or P.Unguided() or P.dset or P.Syncing() then return nil end
  local r = CQ.Row(id)
  if not r or r.k == "seen" or r.k == "never" then return nil end
  if r.k == "next" then return (not r.after or (st and st.done or QS.done)[r.after]) and "now" or "wait" end
  return r.k
end
-- skipped for good (in "My quests" what you take yourself is yours to do)
function CQ.Never(id)
  if P.Unguided() then return false end
  local r = CQ.Row(id)
  return r ~= nil and r.k == "never"
end
-- the quest somebody said "after this one" about: it's finished first
function CQ.Before(id, st)
  for _, r in pairs(Q.char and type(Q.char.classPick) == "table" and Q.char.classPick or {}) do
    if type(r) == "table" and r.k == "next" and r.after == id and not (st and st.done or QS.done)[id] then return true end
  end
  return false
end
function CQ.Picked(id) return CQ.Of(id) ~= nil end
-- (said "now" or "after this one": also when it's further above your level than your route goes)
function CQ.Pulled(id) local k = CQ.Of(id); return k == "now" or k == "wait" end
local pulls
function CQ.Pulls()
  if pulls then return pulls end
  pulls = {}
  local had = {}
  for id, r in pairs(Q.char and type(Q.char.classPick) == "table" and Q.char.classPick or {}) do
    if type(r) == "table" and (r.k == "now" or r.k == "next") then
      for _, q in ipairs((chain(id) or { ids = { id } }).ids) do if not had[q] and not QS.done[q] and CQ.Pulled(q) then had[q] = true; pulls[#pulls + 1] = q end end
    end
  end
  table.sort(pulls)
  return pulls
end
local function forget() wipe(memo); pulls = nil end
-- the quest you were on is handed in, given up or taken off the route: the class quest's turn
local function settle()
  for id in pairs(store()) do
    local r = row(id)
    if r and r.k == "next" then
      local q = r.after
      -- (failed, or a setting took it off the route meanwhile: it isn't finished any more)
      local stuck = q and (QS.log[q] and QS.log[q].failed == true or P.Excluded(q)) and true or false
      if q and QS.log[q] and not stuck then r.on = true
      elseif not q or stuck or QS.done[q] or r.on or Q.char.skipped[q] or P.later[q] or not QS:Available(q) then r.k, r.after, r.on = "now", nil, nil end
    end
  end
end

-- a class quest thrown out of your log, at any step of the chain: you don't want it now after all
Q:On("QUEST_REMOVED", function(id)
  if type(id) ~= "number" or Q.Secret(id) then return end
  Q.After(1.5, function()
    if not (Q.char and Q.ready) or QS.done[id] or QS.log[id] then return end
    local r = CQ.Row(id)
    if r and r.k ~= "seen" and r.k ~= "never" then store()[id] = { k = "seen", lv = Q.player.level or 1 }; forget(); P:Replan(0.5) end
  end)
end)

-- ------------------------------------------------------------------ is there a new one?
-- is this a time to ask? (your own quests only, a dungeon / event / secret on top, a leader's route: it waits)
local function here()
  return Q.ready and D:Ready() and not Q.off and Q.char and Q.char.surveyDone and Q.prefs and Q.prefs.classQuests ~= false and not (Q.CollectOnly and Q.CollectOnly())
    and not (Q.First and Q.First.Busy()) and not P.Unguided() and not P.dset and not P.Syncing()
end
-- the class quests you can take now and weren't asked about, the highest level first
function CQ.New()
  local out, set, lv = {}, AT.ClassQuests(), Q.player.level or 1
  for id, i in pairs(set) do
    -- (grey ones: too late to stop for)
    if not row(id) and (i.level or 1) > QS.GreyLevel(lv) and not QS.log[id] and not Q.char.skipped[id] and QS:Available(id) then
      -- (one that only sends you to another that is open too: that one is the question)
      local to = i.breadcrumbFor
      local m = P.Meta(id)
      -- (nobody knows where it starts or where it's done: the route couldn't take you there)
      local known = m and (#m.givers > 0 or P.HasStartItem(i)) and not P.Nowhere(m)
      if known and not (to and set[to] and QS:Available(to)) and not CQ.Row(id) then out[#out + 1] = id end
    end
  end
  -- (of the same level the nearest one)
  local me, far = D:PlayerPos(), {}
  for _, id in ipairs(out) do
    local k = (set[id].givers or {})[1]
    local p = me and k and D.Nearest(me, D:Points(k))
    far[id] = set[id].startItem and 0 or p and (p.i == me.i and D.Dist(me, p) or 1e6) or 1e7
  end
  table.sort(out, function(a, b)
    local x, y = set[a].min or 0, set[b].min or 0
    if x ~= y then return x > y end
    if far[a] ~= far[b] then return far[a] < far[b] end
    return a < b
  end)
  return out
end
-- all that comes of it from here on, this quest first
local function rest(id)
  local c = chain(id)
  local out, seen = { id }, { [id] = true }
  if not c then return out end
  local more = true
  while more do
    more = false
    for _, q in ipairs(c.ids) do
      if not seen[q] and not QS.done[q] and ((D:Quest(q) or {})[3] or 1) <= max(Q.player.level or 1, (D:Quest(id) or {})[3] or 1) then
        for _, b in ipairs(c.set[q]) do if seen[b] then seen[q] = true; out[#out + 1] = q; more = true; break end end
      end
    end
  end
  return out
end
-- { spells = { names }, items = { ids }, xp, guess, copper, n = quests, dark = quests nobody knows the rewards of }
function CQ.Gives(id)
  local ids = rest(id)
  local g = HB.ClassGives(ids)
  local r = { spells = {}, items = {}, xp = 0, copper = 0, n = #ids, dark = 0 }
  for _, e in ipairs(g) do if e.spell then r.spells[#r.spells + 1] = e.name elseif e.item then r.items[#r.items + 1] = e.item end end
  for _, q in ipairs(ids) do
    local xp, known = QS.RewardXP(q, Q.player.level or 1)
    r.xp, r.copper = r.xp + (xp or 0), r.copper + (QS.RewardMoney(q) or 0)
    if not known then r.guess = true end
    if not QS.RewardKnown(q) then r.dark = r.dark + 1 end
  end
  return r
end
-- where it begins: "Name, Zone" (or the item that starts it)
local function start(id)
  local i = QS:Info(id) or {}
  if i.startItem then return (K.ItemLook(i.startItem)) end
  local k = (i.givers or {})[1]
  if not k then return nil end
  local p = D.Nearest(D:PlayerPos(), D:Points(k)) or (D:Points(k) or {})[1]
  local z = p and P.AreaOf(p)
  local n = z and C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(z)
  if type(n) ~= "string" or n == "" or Q.Secret(n) then n = z and D.db.area and D.db.area[z] and D.db.area[z][1] end
  z = n
  return (D:Name(k) or "?") .. (z and ", " .. z or "")
end
-- the quest you're on: the first one on the route that is in your log, else the first one it goes for (not one of the same chain)
function CQ.Current(id)
  local c, any = chain(id), nil
  for n, s in ipairs(P.steps or {}) do
    if n > 6 then break end
    if s.type == "accept" or s.type == "complete" or s.type == "turnin" then
      for _, q in ipairs(s.quests or {}) do
        if q ~= id and not Q.char.skipped[q] and not P.later[q] and not (c and c.set[q]) then
          if QS.log[q] then return q end
          any = any or q
        end
      end
    end
  end
  return any
end

-- ------------------------------------------------------------------ the card
local W, PAD = 330, 14
local card
local function side(b) T.RFill(b, T.c.bg2, 5); T.Border(b, T.c.line, 5); T.Glow(b, 0.07, 5) end
local function high(fs, w) fs:SetWidth(w); local h = fs:GetStringHeight(); return type(h) == "number" and not Q.Secret(h) and max(12, h) or 28 end
local ANSWERS = {
  { "now", "Do it now", "Leave what you're doing. The route goes there first." },
  { "next", "After this quest", "First you finish: %s" },
  { "near", "When I'm near", "It joins the route when you come by anyway." },
  { "never", "Skip this one", "It will not appear in your route again.", bad = true },
}
local function build()
  card = CreateFrame("Frame", "QuesticusClassQuest", UIParent)
  card:Hide()
  card:SetFrameStrata("DIALOG"); card:SetClampedToScreen(true); card:EnableMouse(true); card:SetMovable(true); card:RegisterForDrag("LeftButton")
  T.RFill(card, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.98 }, 6)
  T.Border(card, T.c.accent, 6)
  local at = T.GoodPlace(Q.db.classCard)
  if at then card:SetPoint(at[1], UIParent, at[1], at[2], at[3]) else card:SetPoint("TOP", UIParent, "TOP", 0, -120) end
  card:SetScript("OnDragStart", card.StartMoving)
  card:SetScript("OnDragStop", function(s) s:StopMovingOrSizing(); Q.db.classCard = T.PlaceOf(s) or Q.db.classCard end)
  card.id = false
  card.icon = card:CreateTexture(nil, "ARTWORK"); card.icon:SetSize(38, 38); card.icon:SetPoint("TOPLEFT", PAD, -PAD)
  card.head = T.Text(card, 12, T.c.accent); card.head:SetPoint("TOPLEFT", PAD + 48, -PAD); card.head:SetPoint("RIGHT", -28, 0); card.head:SetWordWrap(false)
  card.name = T.Text(card, 15, T.c.gold); card.name:SetPoint("TOPLEFT", PAD + 48, -PAD - 17); card.name:SetWordWrap(true)
  card.from = T.Text(card, 11, T.c.dim); card.from:SetWordWrap(true)
  card.high = T.Text(card, 11, T.c.bad); card.high:SetWordWrap(true)
  card.get = T.Text(card, 12, T.c.dim); card.get:SetWordWrap(false)
  card.spells = T.Text(card, 12, T.c.good); card.spells:SetWordWrap(true)
  card.sum = T.Text(card, 12, T.c.text); card.sum:SetWordWrap(true)
  card.items, card.b = {}, {}
  local x = T.IconButton(card, "Interface\\Buttons\\UI-StopButton", 14, "Close: the route decides when it's worth it.")
  x:SetPoint("TOPRIGHT", -8, -8)
  x:SetScript("OnClick", function() GameTooltip:Hide(); CQ.Answer("seen") end)
  card.x = x
  for i, a in ipairs(ANSWERS) do
    local b = CreateFrame("Button", nil, card)
    side(b)
    b:SetSize(W - 2 * PAD, 40)
    b.name = T.Text(b, 13, T.c.text); b.name:SetPoint("TOPLEFT", 10, -6); b.name:SetPoint("RIGHT", -8, 0); b.name:SetWordWrap(false)
    b.sub = T.Text(b, 11, a.bad and T.c.bad or T.c.dim); b.sub:SetPoint("BOTTOMLEFT", 10, 6); b.sub:SetPoint("RIGHT", -8, 0); b.sub:SetWordWrap(false)
    b:SetScript("OnEnter", function(s) T.SetBorderColor(s, unpack(T.c.accent)) end)
    b:SetScript("OnLeave", function(s) T.SetBorderColor(s, unpack(T.c.line)) end)
    b:SetScript("OnClick", function() if a.bad then card.sure = true; CQ.Draw() else CQ.Answer(a[1]) end end)
    card.b[i] = b
  end
  -- "Skip this one": asked once more
  card.warn = T.Text(card, 14, T.c.bad); card.warn:SetWordWrap(true)
  card.ask = T.Text(card, 12, T.c.text); card.ask:SetWordWrap(true)
  card.yes = T.Button(card, "Yes, skip it", (W - 2 * PAD) / 2 - 4, 28)
  card.yes:SetScript("OnClick", function() if card.sure then CQ.Answer("never") end end)
  card.no = T.Button(card, "Go back", (W - 2 * PAD) / 2 - 4, 28)
  card.no:SetScript("OnClick", function() card.sure = false; CQ.Draw() end)
  local acc = 0
  card:SetScript("OnUpdate", function(s, el)
    acc = acc + el
    if acc < 0.3 then return end
    acc = 0
    -- (a fight began: it comes back after it. Names, pictures and spells the game still had to fetch: drawn again)
    if Q.Ask.Busy() and not (GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()) then s:Hide(); CQ.Soon(5) return end
    if (s.dark or s.spell) and s.tries < 20 then s.tries = s.tries + 1; CQ.Draw() end
  end)
  CQ.card = card
end
local function itemIcon(i)
  local b = card.items[i]
  if b then return b end
  b = CreateFrame("Button", nil, card)
  b:SetSize(32, 32)
  side(b)
  b.pic = b:CreateTexture(nil, "ARTWORK"); b.pic:SetPoint("TOPLEFT", 2, -2); b.pic:SetPoint("BOTTOMRIGHT", -2, 2); b.pic:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  b:SetScript("OnEnter", function(s) GameTooltip:SetOwner(s, "ANCHOR_RIGHT"); pcall(GameTooltip.SetItemByID, GameTooltip, s.item); GameTooltip:Show() end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  card.items[i] = b
  return b
end
function CQ.Draw()
  local id = card.id
  local i, g = QS:Info(id) or {}, CQ.Gives(id)
  local w = W - 2 * PAD
  local cls = Q.player and Q.player.class
  local at = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[cls or ""]
  if at then card.icon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"); card.icon:SetTexCoord(at[1], at[2], at[3], at[4])
  else card.icon:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon"); card.icon:SetTexCoord(0, 1, 0, 1) end
  card.head:SetText(L["A class quest is available now!"])
  card.name:SetText(i.title or (D:Quest(id) or {})[1] or "?")
  local y = PAD + 17 + high(card.name, w - 48) + 3
  local where = start(id)
  card.from:ClearAllPoints(); card.from:SetPoint("TOPLEFT", PAD + 48, -y)
  card.from:SetText(where and L("Begins at: %s", where) or "")
  if where then y = y + high(card.from, w - 48) end
  -- (it opens before you're strong enough for it, by its own level)
  local above = (i.level or 0) - (Q.player.level or 1)
  card.high:SetShown(above > 2)
  if above > 2 then
    card.high:ClearAllPoints(); card.high:SetPoint("TOPLEFT", PAD + 48, -y - 3)
    card.high:SetText(L("It is a level %d quest: %d levels above you.", i.level, above)); y = y + 3 + high(card.high, w - 48)
  end
  y = max(y, PAD + 38) + 10
  local function line(fs, text, gap)
    fs:SetShown(text ~= nil)
    if not text then return end
    fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", PAD, -y); fs:SetText(text)
    y = y + high(fs, w) + (gap or 5)
  end
  line(card.get, g.n > 1 and L("What you get, for %d quests in a row", g.n) or L["What you get"])
  line(card.spells, #g.spells > 0 and L("Teaches: %s", table.concat(g.spells, ", ")) or nil)
  local dark = false
  local n = math.min(8, #g.items)
  for k = 1, max(n, #card.items) do
    local it = k <= n and g.items[k]
    if it then
      local b = itemIcon(k)
      local _, icon, _, there = K.ItemLook(it)
      if not there then dark = true end
      b.item = it
      b.pic:SetTexture(icon)
      b:ClearAllPoints(); b:SetPoint("TOPLEFT", PAD + (k - 1) * 37, -y); b:Show()
    else card.items[k]:Hide() end
  end
  if n > 0 then y = y + 38 end
  local sum = {}
  if (Q.player.level or 1) < (Q.player.maxLevel or 60) and g.xp > 0 then sum[#sum + 1] = L("%s XP", (g.guess and "~" or "") .. (BreakUpLargeNumbers and BreakUpLargeNumbers(g.xp) or tostring(g.xp))) end
  if g.copper > 0 then sum[#sum + 1] = QS.MoneyText(g.copper) .. (g.dark > 0 and "+" or "") end
  local text = {}
  if #sum > 0 then text[1] = table.concat(sum, "   ") end
  if g.dark > 0 and #g.items == 0 and #g.spells == 0 then dark = true; text[#text + 1] = L["Its reward isn't known yet."] end
  line(card.sum, #text > 0 and table.concat(text, "\n") or nil)
  card.dark, card.spell = dark, #g.spells == 0         -- (its spells come from the game, seconds later than its items)
  y = y + 5
  local cur = CQ.Current(id)
  for k, a in ipairs(ANSWERS) do
    local b = card.b[k]
    local on = not card.sure and (a[1] ~= "next" or cur ~= nil)
    b:SetShown(on)
    if on then
      b.name:SetText(L[a[2]])
      b.sub:SetText(a[1] == "next" and L(a[3], (QS:Info(cur) or {}).title or (D:Quest(cur) or {})[1] or "?") or L[a[3]])
      b:ClearAllPoints(); b:SetPoint("TOPLEFT", PAD, -y)
      y = y + 45
    end
  end
  for _, f in ipairs({ card.warn, card.ask, card.yes, card.no }) do f:SetShown(card.sure) end
  if card.sure then
    line(card.warn, L["It will not appear in your route again."], 4)
    line(card.ask, L["If you want this quest later, you have to go and do it yourself. Are you sure?"], 10)
    card.no:ClearAllPoints(); card.no:SetPoint("TOPLEFT", PAD, -y)
    card.yes:ClearAllPoints(); card.yes:SetPoint("TOPRIGHT", -PAD, -y)
    y = y + 33
  end
  card.cur = cur or false
  card:SetSize(W, y + PAD - 5)
end
function CQ.Show(id)
  if not card then build() end
  T.Scale(card, math.min(1.4, Q.db.guide.scale or 1))
  -- (the game knows a quest's spells only once it has it loaded)
  if C_QuestLog and C_QuestLog.RequestLoadQuestByID then for _, q in ipairs(rest(id)) do pcall(C_QuestLog.RequestLoadQuestByID, q) end end
  card.id, card.tries, card.dark, card.sure = id, 0, false, false
  CQ.Draw()
  card.dark = true                   -- (looked at again until the game has sent the spells)
  card:Show()
  if PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_OPEN or 875) end
end
function CQ.Answer(k)
  local id, cur = card.id, card.cur or nil
  card:Hide()
  if not id then return end
  if k == "next" and not cur then k = "now" end
  store()[id] = { k = k, lv = Q.player.level or 1, after = k == "next" and cur or nil }
  forget()
  if k ~= "seen" then
    if k == "now" then
      if Q.char.focus then Q.char.focus = nil; Q:Print(L["focus off - back to the normal route"]) end
      wipe(P.prefer)
    end
    P.later[id] = nil
    P.stickKey = nil
    GD.focus = 1
    P:Reset(); P:Build()
  end
  CQ.Soon(1.5)
end

-- ------------------------------------------------------------------ when
-- the first time on a character: what has been open for levels is nothing new (the class page has it, the route weighs it as before)
local function first()
  if Q.char.classSince then return end
  Q.char.classSince = Q.player.level or 1
  for _, id in ipairs(CQ.New()) do
    if ((D:Quest(id) or {})[3] or 1) < Q.char.classSince - 1 then store()[id] = { k = "seen", lv = Q.char.classSince } end
  end
  forget()
end
local due = false
function CQ.Look()
  forget()
  if not here() then if card then card:Hide() end return end
  first()
  settle()
  if card and card:IsShown() then
    -- (taken, done or gone meanwhile)
    if QS.log[card.id] or not QS:Available(card.id) then card:Hide() else return end
  end
  local new = CQ.New()
  if #new == 0 then return end
  if Q.Ask.Busy() or Q.Ask.card and Q.Ask.card:IsShown() then CQ.Soon(5) return end
  CQ.Show(new[1])
end
function CQ.Soon(sec)
  if due then return end
  due = true
  Q.After(sec or 2, function() due = false; CQ.Look() end)
end
Q:On("PLAYER_LEVEL_UP", function() CQ.Soon(3) end)
Q:On("QC_QUESTS_CHANGED", function() forget(); if Q.ready and Q.char then settle() end CQ.Soon(2) end)
Q:On("QC_PREFS_CHANGED", function() forget(); if card and card:IsShown() and not here() then card:Hide() end CQ.Soon(3) end)
Q:On("QC_READY", function(ok) if ok then CQ.Soon(8) end end)
Q:On("QC_PLAN_UPDATED", function() CQ.Soon(6) end)
