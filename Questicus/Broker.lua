-- Questicus on a data bar (user 2026-12-30: "Make Questicus Natively compatible with ellesmere databar, show me designs first"; 2026-12-31, picked:
-- "C for databar"): one block, you choose what is in it, and one card with the rest under the mouse.
-- EllesmereUI's Data Bars show other addons through their block "Broker Plugin", which lists every LibDataBroker launcher; so do Titan Panel,
-- ChocolateBar, Bazooka and others. The block is added over there, by the player: no addon can put one on the bar. The library isn't shipped with
-- Questicus (EllesmereUI has it, as most bars do); without one nothing happens here.
-- Left-click: the guide. Right-click: skip, pause, options. The mouse wheel on it: the card goes through the next steps.
local Q = Questicus
local L = Q.L
local T, D, P, GD, TK, QS = Q.T, Q.Data, Q.Planner, Q.Guide, Q.Tuck, Q.Quests
local BK = {}
Q.Broker = BK
local NAME = "Questicus"
local floor, max, min = math.floor, math.max, math.min

local function lib()
  local LS = rawget(_G, "LibStub")
  if not LS then return nil end
  local ok, l = pcall(function() return LS:GetLibrary("LibDataBroker-1.1", true) end)
  return ok and type(l) == "table" and l or nil
end
function BK.Ready() return BK.obj ~= nil end

-- ------------------------------------------------------------------ what it can say
local function num(v) if v == nil or Q.Secret(v) then return nil end return tonumber(v) end
local function readyQuests() local n = 0; for _, e in pairs(QS.log or {}) do if e.complete and e.failed ~= true then n = n + 1 end end return n end
-- percent of the level, nil at 60
local function part()
  local x, m = num(UnitXP and UnitXP("player")), num(UnitXPMax and UnitXPMax("player"))
  if not (x and m) or m <= 0 or (Q.player.level or 1) >= 60 then return nil end
  return floor(100 * x / m)
end
-- (gold alone: 139g. Less than one: silver and copper)
local function gold(v) return v >= 10000 and floor(v / 10000) .. "g" or Q.ProfGuide.Coin(v) end
-- what you save for (Economics, Save for something), and what you have: worked out again every 20 s at most
local goalAt, goalIs
local function goal()
  local now = GetTime and GetTime() or 0
  if not goalAt or now - goalAt > 20 or now < goalAt then
    goalAt = now
    local ok, g = pcall(Q.Feeds.Eco.Goal)
    goalIs = ok and g or nil
  end
  local have = Q.Purse.Now()
  if not (goalIs and have) or (goalIs.cost or 0) <= 0 then return nil end
  return goalIs, have
end
-- a step in a few words: without what stands in brackets (the creatures, by name), and not longer than MOST letters: the bar measures the text and
-- a long one would push its other blocks away
BK.MOST = 40
function BK.Short(s)
  s = tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  local bare = s:gsub("%s*%b()", "")
  if bare:find("%S") then s = bare end
  local ch = {}
  for c in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do ch[#ch + 1] = c end
  if #ch <= BK.MOST then return s end
  return (table.concat(ch, "", 1, BK.MOST - 2):gsub("[%s,]+$", "")) .. "..."
end
BK.PARTS = {
  { "step", "Next step", true, function(n) return BK.Short(n.text) end },
  -- (tens from 100 yards on: every new number would push the blocks beside it to and fro)
  { "dist", "Distance", true, function(n) local w, yd = TK.Dist(); if not n.step then return nil end if yd and yd >= 100 and yd < D.FAR and not n.step.run then return L("%d yd", floor(yd / 10) * 10) end return w end },
  { "ready", "Quests ready", false, function() local n = readyQuests(); return n > 0 and L("%d ready", n) or nil end },
  { "level", "Level", true, function() local p = part(); return p and p .. "%" or nil end },
  { "gold", "Gold goal", false, function() local g, have = goal(); return g and L("%s of %s", gold(have), gold(g.cost)) or nil end },
}
function BK.Cfg()
  if type(Q.db.broker) ~= "table" then Q.db.broker = {} end
  return Q.db.broker
end
function BK.On(key) local v = BK.Cfg()[key]; if v == nil then for _, p in ipairs(BK.PARTS) do if p[1] == key then return p[3] end end end return v == true end
function BK.Set(key, v) BK.Cfg()[key] = v and true or false; BK.Refresh() end
-- (a "|" alone starts a colour code in the game's text)
function BK.Text()
  if not (Q.char and Q.char.surveyDone) then return NAME end
  local n, out = TK.Now(true), {}
  for _, p in ipairs(BK.PARTS) do
    if BK.On(p[1]) then
      local ok, t = pcall(p[4], n)
      if ok and type(t) == "string" and t ~= "" then out[#out + 1] = t end
    end
  end
  return #out > 0 and table.concat(out, "  ||  ") or NAME
end

-- ------------------------------------------------------------------ the card
local W, ROWS, KEYS = 372, 6, 3
local card
local look = 0                      -- steps ahead of the one you're on
local function height(fs) local h = fs:GetStringHeight(); return type(h) == "number" and not Q.Secret(h) and max(12, h) or 16 end
local function make()
  card = CreateFrame("Frame", "QuesticusBarCard", UIParent)
  card:Hide()
  card:SetFrameStrata("TOOLTIP")
  card:SetClampedToScreen(true)
  card:SetWidth(W)
  T.RFill(card, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.97 }, 6)
  T.Border(card, T.c.line, 6)
  card.head = T.Text(card, 14, T.c.accent); card.head:SetPoint("TOPLEFT", 14, -12); card.head:SetWordWrap(true)
  card.right = T.Text(card, 12, T.c.dim); card.right:SetPoint("TOPRIGHT", -14, -13); card.right:SetJustifyH("RIGHT"); card.right:SetWordWrap(false)
  card.rows, card.keys = {}, {}
  for i = 1, ROWS do
    local r = { t = T.Text(card, 12, T.c.dim), v = T.Text(card, 12, T.c.text) }
    r.v:SetJustifyH("RIGHT"); r.t:SetWordWrap(false); r.v:SetWordWrap(false)
    r.back = card:CreateTexture(nil, "ARTWORK"); r.back:SetColorTexture(0, 0, 0, 0.6); r.back:SetHeight(5)
    r.fill = card:CreateTexture(nil, "OVERLAY"); r.fill:SetHeight(5)
    card.rows[i] = r
  end
  card.cut = card:CreateTexture(nil, "ARTWORK"); card.cut:SetHeight(1)
  for i = 1, KEYS do
    local r = { t = T.Text(card, 12, T.c.text), v = T.Text(card, 12, T.c.accent) }
    r.v:SetJustifyH("RIGHT"); r.t:SetWordWrap(false); r.v:SetWordWrap(false)
    card.keys[i] = r
  end
  local acc = 0
  card:SetScript("OnUpdate", function(s, el)
    acc = acc + el
    if acc < 0.5 then return end
    acc = 0
    -- (the bar went away under the mouse: nobody says that it left)
    if not (s.anchor and s.anchor:IsVisible()) then s:Hide() return end
    BK.Paint()
  end)
end
-- the step you look at with the wheel, and the one after it
local function stepAt(i) return P.steps and P.steps[(GD.focus or 1) + i] end
local function between(a, b)
  if not (a and b and a.point and b.point and a.point.i == b.point.i) then return nil end
  local d = D.Dist(a.point, b.point)
  return type(d) == "number" and d == d and d < D.FAR and L("%d yd", floor(d)) or nil
end
-- { head, right, rows = { { text, value, how full (0-1) or nil, colour of the text, of the value } } }
function BK.Lines()
  local n, out = TK.Now(), { rows = {} }
  local function add(t, v, full, c, vc) if #out.rows < ROWS then out.rows[#out.rows + 1] = { t, v or "", full, c, vc } end end
  local s = n.step
  if s and look > 0 then
    while look > 0 and not stepAt(look) do look = look - 1 end
    s = stepAt(look)
  elseif not s then look = 0 end
  if look > 0 and s then out.head, out.right = GD.StepText(s, true), L("Step %d", (GD.focus or 1) + look)
  else out.head, out.right = n.text, n.dist end
  if s then
    for i = 1, 2 do local x = stepAt(look + i); if x then add(L("Then: %s", GD.StepText(x, true)), between(stepAt(look + i - 1), x)) end end
  end
  local q = readyQuests()
  if q > 0 then add(L["Quests ready to hand in"], tostring(q), nil, nil, T.c.good) end
  local p, lv = part(), Q.player.level or 1
  if p then
    local ttl = Q.Details and Q.Details:TimeToLevel()
    add(L("Level %d", lv), p .. "%" .. (ttl and ", " .. L("%s to %d", ttl, lv + 1) or ""), p / 100)
  end
  local g, have = goal()
  if g then add(g.title, L("%s of %s", gold(have), gold(g.cost)), min(1, have / g.cost)) end
  local TL = Q.Talents
  local ok, keys = pcall(TL.Next)
  if ok and keys and #keys > 0 then
    local tr = TL.Tree(Q.player.class)
    local e = tr and tr.by and tr.by[keys[1]]
    add(#keys == 1 and L["1 talent point to spend"] or L("%d talent points to spend", #keys), e and TL.Look(e, 1) or "", nil, T.c.text, T.c.gold)
  end
  return out
end
function BK.Paint()
  if not (card and card:IsShown()) then return end
  local l = BK.Lines()
  local function ink(fs, c) fs:SetTextColor(c[1], c[2], c[3]) end
  ink(card.head, T.c.accent); ink(card.right, T.c.dim)
  card.right:SetText(l.right or "")
  local rw = l.right and card.right:GetStringWidth() or 0
  rw = type(rw) == "number" and not Q.Secret(rw) and min(150, rw + 10) or 100
  card.head:SetWidth(W - 28 - (l.right and rw or 0)); card.head:SetText(l.head or NAME)
  local y = 12 + height(card.head) + 8
  for i, r in ipairs(card.rows) do
    local x = l.rows[i]
    r.t:SetShown(x ~= nil); r.v:SetShown(x ~= nil); r.back:SetShown(x ~= nil and x[3] ~= nil); r.fill:SetShown(x ~= nil and x[3] ~= nil and x[3] > 0)
    if x then
      ink(r.t, x[4] or T.c.dim); ink(r.v, x[5] or T.c.text)
      r.v:ClearAllPoints(); r.v:SetPoint("TOPRIGHT", -14, -y); r.v:SetText(x[2])
      local vw = r.v:GetStringWidth()
      vw = type(vw) == "number" and not Q.Secret(vw) and vw or 60
      r.t:ClearAllPoints(); r.t:SetPoint("TOPLEFT", 14, -y); r.t:SetWidth(max(60, W - 28 - vw - 10)); r.t:SetText(x[1])
      y = y + 18
      if x[3] then
        r.back:ClearAllPoints(); r.back:SetPoint("TOPLEFT", 14, -y); r.back:SetWidth(W - 28)
        r.fill:ClearAllPoints(); r.fill:SetPoint("TOPLEFT", 14, -y); r.fill:SetWidth(max(1, (W - 28) * x[3])); r.fill:SetColorTexture(T.c.accent[1], T.c.accent[2], T.c.accent[3], 1)
        y = y + 11
      end
    end
  end
  card.cut:SetColorTexture(T.c.line[1], T.c.line[2], T.c.line[3], 0.8)
  card.cut:ClearAllPoints(); card.cut:SetPoint("TOPLEFT", 14, -y - 2); card.cut:SetPoint("TOPRIGHT", -14, -y - 2)
  y = y + 9
  local f = GD.Frame()
  for i, k in ipairs({ { L["Left-click"], f and f:IsShown() and L["Close the guide"] or L["Open the guide"] }, { L["Right-click"], L["Skip, pause, options"] }, { L["Mouse wheel"], L["Look at the next steps"] } }) do
    local r = card.keys[i]
    ink(r.t, T.c.text); ink(r.v, T.c.accent)
    r.t:ClearAllPoints(); r.t:SetPoint("TOPLEFT", 14, -y); r.t:SetText(k[1])
    r.v:ClearAllPoints(); r.v:SetPoint("TOPRIGHT", -14, -y); r.v:SetText(k[2])
    y = y + 16
  end
  card:SetHeight(y + 9)
end
-- in the lower half of the screen things open upwards
local function low(a)
  local b, s, h = num(a:GetBottom()), num(a:GetEffectiveScale()), num(UIParent:GetHeight())
  return b ~= nil and h ~= nil and b * (s or 1) / (num(UIParent:GetEffectiveScale()) or 1) <= h / 2
end
local function onEnter(a)
  if type(a) ~= "table" or not a.GetBottom or not (Q.char and Q.db) then return end
  -- (its menu is open there: that first)
  local p = Q.RunWindow and Q.RunWindow.pop
  if p and p:IsShown() and p.anchor == a then return end
  if not card then make() end
  look, card.anchor = 0, a
  card:ClearAllPoints()
  if low(a) then card:SetPoint("BOTTOMLEFT", a, "TOPLEFT", 0, 6) else card:SetPoint("TOPLEFT", a, "BOTTOMLEFT", 0, -6) end
  card:Show()
  BK.Paint()
end
local function onLeave() look = 0; if card then card:Hide() end end
function BK.Card() return card end

-- ------------------------------------------------------------------ clicks
local function menu(a)
  local out, n = {}, TK.Now(true)
  if TK.CanSkip(n.step) then out[#out + 1] = { L[TK.SkipLabel(n.step)], n.text, function() GD.SkipStep() end } end
  if P.Paused() or not (Q.Today and Q.Today.On()) then out[#out + 1] = { P.Paused() and L["Go on"] or L["Pause"], nil, function() P.SetPaused(not P.Paused()) end } end
  out[#out + 1] = { L["What the block shows"], L["Your choice, under Options, General."], function() Q:ShowOptions("General") end }
  out[#out + 1] = { L["Options"], nil, function() Q:ShowOptions() end }
  onLeave()
  local RW = Q.RunWindow
  RW.Popup(a, out)
  local p = RW.pop
  if p and p:IsShown() then
    p:ClearAllPoints()
    if low(a) then p:SetPoint("BOTTOMLEFT", a, "TOPLEFT", 0, 4) else p:SetPoint("TOPLEFT", a, "BOTTOMLEFT", 0, -4) end
  end
end
local function onClick(a, btn)
  if not (Q.char and Q.db) then return end
  if btn == "RightButton" then if type(a) == "table" and a.GetBottom then menu(a) else Q:ShowOptions() end
  else Q:ToggleGuide(); BK.Paint() end
end
local function onWheel(_, delta)
  if Q.Secret(delta) or not (card and card:IsShown()) then return end
  look = max(0, look + (delta < 0 and 1 or -1))
  while look > 0 and not stepAt(look) do look = look - 1 end
  BK.Paint()
end

-- ------------------------------------------------------------------ the block
-- does a bar show the block? nil: the library keeps its list elsewhere, nobody can say. (mine: only who asked for this block by name - some bars
-- listen to every block, also to those they don't show)
local function shown(mine)
  local l = lib()
  local ev = l and type(l.callbacks) == "table" and rawget(l.callbacks, "events")
  if type(ev) ~= "table" then return nil end
  for i, k in ipairs({ "LibDataBroker_AttributeChanged_" .. NAME, "LibDataBroker_AttributeChanged_" .. NAME .. "_text", "LibDataBroker_AttributeChanged", "LibDataBroker_AttributeChanged__text" }) do
    if mine and i > 2 then break end
    local w = rawget(ev, k)
    if type(w) == "table" and next(w) then return true end
  end
  return false
end
-- "Hide the minimap button while it's there" (user 2026-12-31: "1 yes"; off unless ticked): only while a bar really has it, so there's always one of them
function BK.HidesMinimap() return Q.db ~= nil and BK.Cfg().noMinimap == true and BK.obj ~= nil and shown(true) == true end
local hid = false
local function minimap()
  local h = BK.HidesMinimap()
  if h ~= hid then hid = h; if Q.Minimap then Q.Minimap:Refresh() end end
end
function BK.SetNoMinimap(v) BK.Cfg().noMinimap = v and true or nil; minimap() end
function BK.Refresh()
  if not (BK.obj and Q.char and Q.db) then return end
  minimap()
  -- (nobody shows it: nothing to work out)
  if shown() == false then return end
  local ok, t = pcall(BK.Text)
  if ok and BK.obj.text ~= t then BK.obj.text = t end      -- (the library tells the bar)
end
function BK.Register()
  if BK.obj then return true end
  local l = lib()
  if not l then return false end
  local ok, o = pcall(function()
    return l:GetDataObjectByName(NAME) or l:NewDataObject(NAME, { type = "data source", label = NAME, text = NAME, icon = Q.MEDIA .. "icon",
      OnClick = onClick, OnEnter = onEnter, OnLeave = onLeave, OnMouseWheel = onWheel })
  end)
  if not ok or type(o) ~= "table" then return false end
  BK.obj = o
  local w, acc = Q.Worker(), 0
  w:SetScript("OnUpdate", function(_, el)
    acc = acc + el
    if acc < 1 then return end
    acc = 0
    BK.Refresh()
  end)
  return true
end
-- (at login every addon, and whichever copy of the library wins, is loaded)
Q:On("PLAYER_LOGIN", function() BK.Register() end)
Q:On("QC_READY", function() BK.Register(); BK.Refresh() end)
for _, e in ipairs({ "QC_PLAN_UPDATED", "QC_QUESTS_CHANGED", "QC_SETTINGS", "PLAYER_LEVEL_UP" }) do
  Q:On(e, function()
    if e == "QC_SETTINGS" or e == "PLAYER_LEVEL_UP" then goalAt = nil end
    if BK.obj then Q.Throttle("broker", 0.2, function() BK.Refresh(); BK.Paint() end) end
  end)
end
