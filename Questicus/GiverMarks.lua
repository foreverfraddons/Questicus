-- What stands over somebody with a quest for you or who takes one (user 2026-12-26: "it's vague to new users ... it should display more information,
-- like available after this, or in your route step xx"; "Use mix 1", design board MixGrow): the closer you are the more it says. Far away the
-- number of the step, as on the map; close by a tag with the step and the quest, or what comes first; with the mouse on him the whole answer.
-- Who gets one: Marks.lua. Drawn on the nameplate, never in the way of the mouse.
local Q = Questicus
local L = Q.L
local T = Q.T
local D, P, QS = Q.Data, Q.Planner, Q.Quests
local M = Q.Marks
local GM = {}
Q.GiverMarks = GM
GM.WIDE = 230
GM.NEAR, GM.FAR = 25, 32           -- yards: closer than this the tag, further than that the number again
local SIGN = { accept = "Interface\\GossipFrame\\AvailableQuestIcon", turnin = "Interface\\GossipFrame\\ActiveQuestIcon" }
GM.SIGN = SIGN
local DARK, INK = { 0.11, 0.095, 0.08 }, { 0.10, 0.075, 0.05 }

-- ------------------------------------------------------------------ who, and what for
-- { [npc] = { { id, kind = "accept" / "turnin", step = its number on your route (nil: not on it), title, point, ready, after = the quest that comes first,
--   level = from that level on, left, all = things still to do of so many }, ... the most urgent first } }
local function open(id)
  local e = QS.log[id]
  local left, all = 0, 0
  for _, o in ipairs(e and e.objectives or {}) do
    all = all + 1
    if type(o) == "table" and not (o.finished or o.done or o[2] == true) then left = left + 1 end
  end
  return left, all
end
function GM.Collect()
  local by, seen = {}, {}
  local function npc(key) return type(key) == "string" and key:sub(1, 1) == "c" and tonumber(key:sub(2)) or nil end
  local function add(who, e)
    if not who or not e.id or seen[who .. e.kind .. e.id] then return end
    seen[who .. e.kind .. e.id] = true
    by[who] = by[who] or {}
    table.insert(by[who], e)
  end
  local steps = P.steps or {}
  local handed = {}                              -- quest -> the step that hands it in
  for i, s in ipairs(steps) do if s.type == "turnin" then for _, q in ipairs(s.quests or {}) do handed[q] = handed[q] or i end end end
  local lv = Q.player and Q.player.level or 1
  local function accept(s, i)
    local id = s.quests and s.quests[1] or s.stop and s.stop.quest
    local who = s.point and npc(s.point.key)
    if not who or not id or s.startItem then return end
    local info = QS:Info(id)
    local e = { id = id, kind = "accept", step = i, title = s.title or s.titles and s.titles[1] or info and info.title or "", point = s.point, ready = QS:Available(id) and true or false }
    if not e.ready then
      -- (of what it needs, the one your route hands in last)
      local at
      for q in pairs(P.NeedChain(id) or {}) do if q ~= id and handed[q] and handed[q] < i and (not at or handed[q] > at) then at = handed[q]; e.after = (QS:Info(q) or {}).title end end
      if not at and info and (info.min or 1) > lv then e.level = info.min end
      -- (what it needs isn't on the route: the one you have or could take)
      if not at and not e.level then
        local best
        for q in pairs(P.NeedChain(id) or {}) do if q ~= id and (QS.log[q] or QS:Available(q)) and (not best or q < best) then best = q end end
        e.after = best and (QS:Info(best) or {}).title or nil
      end
    end
    add(who, e)
  end
  for i, s in ipairs(steps) do
    if s.type == "accept" or s.stop and s.stop.kind == "accept" then accept(s, i)
    elseif s.type == "turnin" then
      for _, id in ipairs(s.quests or {}) do
        local l = QS.log[id]
        local e = { id = id, kind = "turnin", step = i, title = (QS:Info(id) or {}).title or l and l.title or "", point = s.point, ready = l and l.complete and true or false }
        -- (not in your log yet: who gives it says enough)
        if l then if not e.ready then e.left, e.all = open(id) end; add(s.point and npc(s.point.key), e) end
      end
    end
    for _, part in ipairs(s.inside or {}) do
      local x = part.step
      if type(x) == "table" and (x.type == "accept" or x.stop and x.stop.kind == "accept") then accept(x, i) end
    end
  end
  -- finished ones your route says nothing about
  for id, l in pairs(QS.log) do
    if l.complete then
      local info = QS:Info(id)
      for _, k in ipairs(info and info.enders or {}) do add(npc(k), { id = id, kind = "turnin", title = info.title or l.title or "", ready = true, step = handed[id] }) end
    end
  end
  for _, l in pairs(by) do
    table.sort(l, function(a, b)
      local x, y = a.step or (a.ready and 900 or 999), b.step or (b.ready and 900 or 999)
      if x ~= y then return x < y end
      if a.kind ~= b.kind then return a.kind == "turnin" end
      return a.id < b.id
    end)
  end
  return by
end

-- ------------------------------------------------------------------ in words
local function focus() return Q.Guide and Q.Guide.focus or 1 end
function GM.Turn(e) return e.step ~= nil and e.step == focus() end
-- the tag
function GM.Short(e)
  if e.kind == "turnin" then return e.step and L("Hand in: step %d", e.step) or L["Hand in here"] end
  if e.ready then return L("Step %d: %s", e.step, e.title) end
  return e.after and L("After %s", e.after) or e.level and L("From level %d on", e.level) or L("Step %d: %s", e.step, e.title)
end
-- the second line of the card
function GM.Long(e)
  if e.kind == "turnin" then
    if not e.ready then return (e.all or 0) > 0 and L("%d of %d things still to do. Then hand it in here.", e.left, e.all) or L["Not finished yet. Then hand it in here."] end
    return GM.Turn(e) and L["Hand it in now."] or e.step and L("Step %d of your route. You can hand it in now too.", e.step) or L["You can hand it in here."]
  end
  if e.ready then return GM.Turn(e) and L["Take it now: it is your next step."] or L("Step %d of your route. You can take it now too.", e.step) end
  if e.after then return L("First hand in %s. On your route it is step %d now.", e.after, e.step) end
  if e.level then return L("From level %d on. On your route it is step %d now.", e.level, e.step) end
  return L("Step %d of your route.", e.step)
end
-- for the tooltip: one line
function GM.Line(l) return l[1].title .. ". " .. GM.Long(l[1]) end

-- ------------------------------------------------------------------ the picture
local function build(o)
  local g = CreateFrame("Frame", nil, o)
  g:SetAllPoints(o)
  g:EnableMouse(false)
  local pin = CreateFrame("Frame", nil, g)
  pin:SetSize(26, 26); pin:SetPoint("BOTTOM", o, "BOTTOM", 0, 0); pin:EnableMouse(false)
  pin.disc = pin:CreateTexture(nil, "ARTWORK"); pin.disc:SetAllPoints(); T.Pic(pin.disc, Q.MEDIA .. "pin", 26)
  pin.ring = pin:CreateTexture(nil, "ARTWORK", nil, 1); pin.ring:SetAllPoints(); T.Pic(pin.ring, Q.MEDIA .. "pin_ring", 26)
  pin.n = T.Text(pin, 12, T.c.text); pin.n:SetPoint("CENTER", 0, 0)
  local tag = CreateFrame("Frame", nil, g)
  tag:SetHeight(24); tag:SetPoint("BOTTOM", o, "BOTTOM", 0, 1); tag:EnableMouse(false)
  T.RFill(tag, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.93 }, 12)
  T.Border(tag, T.c.accent, 12)
  tag.disc = tag:CreateTexture(nil, "ARTWORK"); tag.disc:SetSize(20, 20); tag.disc:SetPoint("LEFT", 2, 0); T.Pic(tag.disc, Q.MEDIA .. "pin", 20)
  tag.sign = tag:CreateTexture(nil, "ARTWORK", nil, 2); tag.sign:SetSize(13, 13); tag.sign:SetPoint("CENTER", tag.disc, "CENTER", 0, 0)
  tag.t = T.Text(tag, 12, T.c.text); tag.t:SetPoint("LEFT", tag.disc, "RIGHT", 6, 0); tag.t:SetWordWrap(false)
  local card = CreateFrame("Frame", nil, g)
  card:SetWidth(240); card:SetPoint("BOTTOM", o, "BOTTOM", 0, 2); card:EnableMouse(false)
  T.RFill(card, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.96 }, 6)
  T.Border(card, T.c.accent, 6)
  card.q = T.Text(card, 13, T.c.gold); card.q:SetPoint("TOPLEFT", 10, -8); card.q:SetWidth(220); card.q:SetJustifyH("LEFT"); card.q:SetWordWrap(true)
  card.t = T.Text(card, 12, T.c.text); card.t:SetPoint("TOPLEFT", card.q, "BOTTOMLEFT", 0, -3); card.t:SetWidth(220); card.t:SetJustifyH("LEFT"); card.t:SetWordWrap(true)
  g.pin, g.tag, g.card = pin, tag, card
  g.list, g.unit, g.near, g.mode, g.sig = false, false, false, false, false
  return g
end
local function height(fs, least)
  local h = fs:GetStringHeight()
  return type(h) == "number" and not Q.Secret(h) and h > 0 and h or least
end
local function draw(g, mode)
  local l = g.list
  local e = l[1]
  -- (gold: do it now. Copper: later. Grey: not yet)
  local state = (GM.Turn(e) or e.kind == "turnin") and e.ready and "now" or e.ready and "later" or "locked"
  local sig = mode .. state .. tostring(e.step) .. e.kind .. e.id .. #l .. GM.Short(e) .. (mode == "card" and GM.Long(e) or "")
  if g.sig == sig then return end
  g.sig, g.mode = sig, mode
  g.pin:SetShown(mode == "pin"); g.tag:SetShown(mode == "tag"); g.card:SetShown(mode == "card")
  local fill, line, ink = DARK, T.c.accent, T.c.text
  if state == "now" then fill, ink = T.c.gold, INK elseif state == "locked" then line, ink = T.c.dim, T.c.dim end
  if mode == "pin" then
    local p = g.pin
    p.disc:SetVertexColor(fill[1], fill[2], fill[3], 1)
    local r = state == "now" and DARK or line
    p.ring:SetVertexColor(r[1], r[2], r[3], 1)
    p.n:SetText(e.step and tostring(e.step) or "?"); p.n:SetTextColor(ink[1], ink[2], ink[3], 1)
  elseif mode == "tag" then
    local t = g.tag
    T.SetBorderColor(t, line[1], line[2], line[3], 1)
    t.disc:SetVertexColor(DARK[1], DARK[2], DARK[3], 1)
    T.Pic(t.sign, SIGN[e.kind], 13)
    if t.sign.SetDesaturated then t.sign:SetDesaturated(state == "locked") end
    t.t:SetText(GM.Short(e) .. (#l > 1 and "  +" .. (#l - 1) or ""))
    t.t:SetWidth(0)
    local w = t.t:GetStringWidth()
    if type(w) ~= "number" or Q.Secret(w) then w = 120 end
    -- (a long name is cut, the card has all of it)
    if w > GM.WIDE then w = GM.WIDE; t.t:SetWidth(w) end
    t:SetWidth(w + 40)
  else
    local c = g.card
    c.q:SetText(e.title)
    local text = GM.Long(e)
    if #l > 1 then
      local names = {}
      for i = 2, math.min(4, #l) do names[#names + 1] = l[i].title end
      text = text .. "\n" .. L("Also: %s", table.concat(names, ", ") .. (#l > 4 and " ..." or ""))
    end
    c.t:SetText(text)
    c:SetHeight(height(c.q, 13) + height(c.t, 12) + 20)
  end
end

-- how close is he? The game's own answer when it gives one, else from his spot
local function close(g)
  local reach = g.near and GM.FAR or GM.NEAR
  if CheckInteractDistance and not (InCombatLockdown and InCombatLockdown()) then
    local ok, yes = pcall(CheckInteractDistance, g.unit, 4)
    if ok and not Q.Secret(yes) and yes then return true end
  end
  local me = D:PlayerPos()
  if not me then return true end                 -- (inside, no position: what is on the screen is close)
  local best
  for _, p in ipairs(g.points) do if p.i == me.i then local d = D.Dist(me, p); if d and (not best or d < best) then best = d end end end
  return best == nil or best <= reach
end
local function mode(g)
  if UnitExists and UnitExists("mouseover") then
    local id, guid = M.NPC("mouseover")
    -- (two of the same name beside each other: this one)
    if id == g.npc then local _, his = M.NPC(g.unit); if his == nil or guid == nil or his == guid then return "card" end end
  end
  g.near = close(g)
  return g.near and "tag" or "pin"
end
local shown = {}                                 -- the marks on the screen: overlay -> its picture
function GM.Show(o, npc, list, unit)
  local g = o.giver
  if not g then g = build(o); o.giver = g end
  if g.npc ~= npc then g.near = false end
  g.npc, g.list, g.unit, g.sig = npc, list, unit, false
  g.points = D:Points("c" .. npc)
  shown[o] = g
  draw(g, mode(g))
  g:Show()
  GM.Runner:Show()
end
function GM.Hide(o)
  shown[o] = nil
  if o.giver then o.giver:Hide() end
end
local runner = Q.Worker()
GM.Runner = runner
runner:Hide()
local acc = 0
runner:SetScript("OnUpdate", function(s, el)
  acc = acc + el
  if acc < 0.2 then return end
  acc = 0
  if not next(shown) then s:Hide() return end
  for o, g in pairs(shown) do local on = o:IsVisible(); if not Q.Secret(on) and on then draw(g, mode(g)) end end
end)
Q:On("UPDATE_MOUSEOVER_UNIT", function() acc = 1 end)
-- (the colours of a new look: built again)
Q:On("QC_LOOK", function()
  M.EachOverlay(function(o) if o.giver then o.giver:Hide(); o.giver = false end; shown[o] = nil end)
  M:RefreshPlates()
end)
