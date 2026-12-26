-- The guide tucked away instead of closed (user 2026-12-23: "design a few different way we can tuck the route planner away and
-- bring it back easier rather then just closing it then have to type in the command or find the minmap button" ... "I like all of
-- the tuck aways make them all an option"). Four ways: a tab at the side of the screen, one line, a round button, or on top of
-- the quest tracker. A click brings the guide back; the mouse over it gives a quick look (the step and the next few).
-- Q.db.guide.shown stays on while it's tucked away (off = closed); Q.db.guide.tucked = you tucked it away (kept over a
-- /reload). Tucked away by itself (a fight, the map, a city) is only remembered here: it comes back when that's over.
local Q = Questicus
local L = Q.L
local T, D, P, GD = Q.T, Q.Data, Q.Planner, Q.Guide
local TK = {}
Q.Tuck = TK
local floor, max, min = math.floor, math.max, math.min
local WHITE = "Interface\\Buttons\\WHITE8x8"

TK.STYLES = {
  { "edge", "Edge tab", "A small tab at the side of the screen. Drag it along the edge, or to the other side." },
  { "line", "One line", "Rolls up where it stands: the step and how far it is." },
  { "round", "Round button", "A round button you can put anywhere. The ring is your farm, or your level." },
  { "tracker", "Tracker", "Your route on top of Questicus' quest tracker, no extra window. Without that tracker: the edge tab." },
}
TK.AUTO = { "fight", "map", "city" }

function TK.Cfg()
  local g = Q.db.guide
  if type(g.tuck) ~= "table" then g.tuck = {} end
  if type(g.tuck.auto) ~= "table" then g.tuck.auto = {} end
  return g.tuck
end
-- what you chose
function TK.Picked()
  local s = TK.Cfg().style
  return (s == "line" or s == "round" or s == "tracker") and s or "edge"
end
-- is there a quest tracker of ours to go into?
local function trackerThere()
  local TR = Q.Tracker
  return TR ~= nil and TR.cfg ~= nil and TR.cfg().on and _G.QuesticusTracker ~= nil and not (Q.CollectOnly and Q.CollectOnly())
    and not (Q.Ellesmere and Q.Ellesmere.UseTheirTracker()) or false
end
-- what it is now
function TK.Style()
  -- (in a dungeon the run is what's tucked away: TuckRun.lua)
  if Q.RunWindow and Q.RunWindow.On() then return TK.RunStyle() end
  local s = TK.Picked()
  return s == "tracker" and not trackerThere() and "edge" or s
end

local on = false              -- the guide is tucked away now
local own                     -- ... by itself: "fight", "map" or "city"
local now = {}                -- which of those is the case
function TK.On() return on end
function TK.ByItself() return own end
function TK.InTracker() return on and TK.Style() == "tracker" end

-- ------------------------------------------------------------------ the step in short (also the map's bar)
-- { icon, text, dist (yards, a word, or nil), step }
function TK.Now(short)
  local s = P.steps and P.steps[GD.focus or 1]
  local out = { icon = Q.MEDIA .. "icon", step = s }
  if not (Q.char and Q.char.surveyDone) then out.text = L["Answer a few questions to start."]
  elseif P.Paused() then out.text = L["Route paused."]
  elseif Q.Today and Q.Today.On() then out.text = L["What would you like to do today?"]
  elseif not s then out.text = L["No quests to route right now."]
  else
    out.icon, out.text = GD.StepIcon(s), GD.StepText(s, short)
    out.dist = TK.Dist()
    return out
  end
  out.step = nil
  return out
end
function TK.Dist()
  if Q.OnTaxi() then return L["in flight"] end
  local p, st = GD:Target()
  if not p then return nil end
  if st and st.run then
    local y = Q.RunGuide.Yards(st)
    return y and y > 0 and L("about %d yd", y) or nil, y
  end
  local here = D:PlayerPos()
  if not (here and here.x) then return nil end
  local d = D.Dist(here, p)
  if type(d) ~= "number" or d ~= d then return nil end
  if d >= D.FAR then return L["another continent"] end
  return L("%d yd", floor(d)), d
end
-- Skip on a step, as the guide's own button has it
function TK.SkipLabel(s) return Q.Guide.SkipLabel(s) end
function TK.CanSkip(s) return Q.Guide.CanSkip(s) end
-- the ring of the round button: the farm that runs, else your level; nil = nothing to show
function TK.Part()
  local s = Q.Farm and Q.Farm.Strip and Q.Farm.Strip()
  if s then return s.part or 0 end
  local x, m = UnitXP and UnitXP("player") or 0, UnitXPMax and UnitXPMax("player") or 0
  if type(m) ~= "number" or m <= 0 or (Q.player.level or 1) >= 60 then return nil end
  return x / m
end

-- ------------------------------------------------------------------ the small things that stand for the guide
local chips = {}
local peek
local function chevron(parent, dir, size)
  local t = parent:CreateTexture(nil, "OVERLAY")
  t:SetSize(size or 10, size or 10)
  t:SetTexture(Q.MEDIA .. "up")
  T.Skin(t, T.c.gold)
  t:SetVertexColor(T.c.gold[1], T.c.gold[2], T.c.gold[3], 1)
  function t:Turn(d) if self.SetRotation then self:SetRotation(({ up = 0, left = math.pi / 2, down = math.pi, right = -math.pi / 2 })[d]) end end
  t:Turn(dir)
  return t
end
TK.Chevron = chevron

function TK.Menu(anchor)
  local out = { { L["Bring the guide back"], nil, function() Q:ShowGuide() end } }
  if TK.InRun() then TK.RunItems(out)
  else
    for _, s in ipairs(TK.STYLES) do
      out[#out + 1] = { L[s[2]], L[s[3]], function() TK.SetStyle(s[1]) end, sel = TK.Picked() == s[1] }
    end
  end
  out[#out + 1] = { L["Close"], L["Closes it for good: the minimap button or /qc brings it back."], function() Q:HideGuide() end }
  TK.NoPeek()
  GameTooltip:Hide()
  Q.RunWindow.Popup(anchor, out)
end
local function wire(b)
  b.over, b.dragging, b.moving, b.side = false, false, false, false
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:RegisterForDrag("LeftButton")
  b:SetFrameStrata("MEDIUM")
  b:SetScript("OnClick", function(s, btn)
    if btn == "RightButton" then TK.Menu(s) else GameTooltip:Hide(); Q:ShowGuide() end
  end)
  b:SetScript("OnEnter", function(s) s.over = 0 end)
  b:SetScript("OnLeave", function(s) s.over = false end)
  local acc = 0
  b:SetScript("OnUpdate", function(s, el)
    if s.dragging then s:Drag() return end
    if s.over then
      s.over = s.over + el
      if s.over > 0.25 then s.over = false; if TK.Cfg().look ~= false then TK.Peek(s) end end
    end
    acc = acc + el
    if acc < 0.5 then return end
    acc = 0
    s:Paint()
  end)
  b:SetScript("OnDragStart", function(s) TK.NoPeek(); s.over = false; s:Start() end)
  b:SetScript("OnDragStop", function(s) s:Stop() end)
  b:SetScript("OnHide", function(s) if s.dragging then s:Stop() end; s.over = false end)
end

function TK.NoPeek() if peek then peek:Hide() end; if TK.runPeek then TK.runPeek:Hide() end end
local function screen() return UIParent:GetWidth() or 1600, UIParent:GetHeight() or 900 end
-- the guide's place, in its own units: left, top (from the screen's top left), right
local function guideAt()
  local f = GD.Frame()
  local l, t, r = f and f:GetLeft(), f and f:GetTop(), f and f:GetRight()
  if type(l) ~= "number" or type(t) ~= "number" or type(r) ~= "number" or Q.Secret(l) then return nil end
  local k = (UIParent:GetEffectiveScale() or 1) / (f:GetEffectiveScale() or 1)
  local w, h = screen()
  return l, t - h * k, r, w * k
end

-- 1. a tab at the edge
local EW, EH = 42, 104
function TK.EdgeSpot()
  local e = TK.Cfg().edge
  if type(e) == "table" and type(e.at) == "number" then return e.side == "right" and "right" or "left", max(0, min(1, e.at)) end
  local l, t, r, w = guideAt()
  if not l then return "left", 0.6 end
  local _, h = screen()
  local s = Q.db.guide.scale or 1
  return (l + r) / 2 > w / 2 and "right" or "left", max(0, min(1, 1 + (t - EH / 2) * s / h))
end
local function edge()
  local b = CreateFrame("Button", "QuesticusTuckEdge", UIParent)
  b:SetSize(EW, EH)
  T.RFill(b, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.96 }, 6)
  T.Border(b, T.c.line, 6)
  b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(24, 24); b.icon:SetPoint("TOP", 0, -10)
  b.text = T.Text(b, 11, T.c.accent); b.text:SetPoint("TOPLEFT", 2, -42); b.text:SetPoint("TOPRIGHT", -2, -42)
  b.text:SetJustifyH("CENTER"); b.text:SetWordWrap(true)
  if b.text.SetMaxLines then b.text:SetMaxLines(3) end
  b.arrow = chevron(b, "right", 11); b.arrow:SetPoint("BOTTOM", 0, 9)
  wire(b)
  function b:Place(side, at)
    if not side then side, at = TK.EdgeSpot() end
    local _, h = screen()
    local s = self:GetScale() or 1
    -- (the rounded corners on the screen's side are past it)
    local y = max(EH / 2, min(h / s - EH / 2, at * h / s))
    self:ClearAllPoints()
    if side == "right" then self:SetPoint("RIGHT", UIParent, "BOTTOMRIGHT", 5, y) else self:SetPoint("LEFT", UIParent, "BOTTOMLEFT", -5, y) end
    local dx = side == "right" and -2 or 2
    self.icon:ClearAllPoints(); self.icon:SetPoint("TOP", dx, -10)
    self.arrow:ClearAllPoints(); self.arrow:SetPoint("BOTTOM", dx, 9)
    self.text:ClearAllPoints(); self.text:SetPoint("TOPLEFT", side == "right" and 1 or 5, -42); self.text:SetPoint("TOPRIGHT", side == "right" and -5 or -1, -42)
    self.arrow:Turn(side == "right" and "left" or "right")
    self.side, self.at = side, at
  end
  function b:Start() self.dragging = true end
  function b:Drag()
    if not GetCursorPosition then return end
    local x, y = GetCursorPosition()
    local k = UIParent:GetEffectiveScale() or 1
    local w, h = screen()
    self:Place(x / k > w / 2 and "right" or "left", max(0, min(1, y / k / h)))
  end
  function b:Stop()
    if not self.dragging then return end
    self.dragging = false
    TK.Cfg().edge = { side = self.side, at = self.at }
  end
  function b:Paint()
    local n = TK.Now(true)
    T.Pic(self.icon, n.icon, nil, true)
    self.text:SetText(n.dist or P.Paused() and L["Paused"] or "")
  end
  return b
end

-- 2. one line, where the guide stands (drag it: the guide moves with it)
local function line()
  local b = CreateFrame("Button", "QuesticusTuckLine", UIParent)
  b:SetHeight(30)
  b:SetMovable(true)
  b:SetClampedToScreen(true)
  T.RFill(b, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.96 }, 6)
  T.Border(b, T.c.line, 6)
  b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(18, 18); b.icon:SetPoint("LEFT", 9, 0)
  b.arrow = chevron(b, "down", 10); b.arrow:SetPoint("RIGHT", -9, 0)
  b.dist = T.Text(b, 12, T.c.accent); b.dist:SetPoint("RIGHT", -26, 0)
  b.text = T.Text(b, 12, T.c.text); b.text:SetPoint("LEFT", 34, 0); b.text:SetPoint("RIGHT", b.dist, "LEFT", -8, 0); b.text:SetWordWrap(false)
  wire(b)
  function b:Place()
    self:SetWidth(max(220, min(460, Q.db.guide.w or 330)))
    local l, t = guideAt()
    self:ClearAllPoints()
    if l then self:SetPoint("TOPLEFT", UIParent, "TOPLEFT", l, t) else self:SetPoint("CENTER") end
  end
  function b:Start() if not Q.db.guide.locked then self.moving = true; self:StartMoving() end end
  function b:Stop()
    if not self.moving then return end
    self.moving = false
    self:StopMovingOrSizing()
    local l, t = self:GetLeft(), self:GetTop()
    if type(l) ~= "number" or type(t) ~= "number" then return end
    local _, h = screen()
    t = t - h * (UIParent:GetEffectiveScale() or 1) / (self:GetEffectiveScale() or 1)
    -- (the line has the guide's scale: the same numbers are the guide's place)
    Q.db.guide.at = { "TOPLEFT", l, t }
    local f = GD.Frame()
    if f then f:ClearAllPoints(); f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", l, t); f.ccOwnSpot, f.__fromDock = true, nil end
    self:Place()
  end
  function b:Paint()
    local n = TK.Now(true)
    T.Pic(self.icon, n.icon, nil, true)
    self.text:SetText(n.text)
    self.dist:SetText(n.dist or "")
  end
  b:HookScript("OnHide", function(s) if s.moving then s:Stop() end end)
  return b
end

-- 3. a round button anywhere, the farm (or your level) as a ring round it
local DOTS = 30
local function round()
  local b = CreateFrame("Button", "QuesticusTuckRound", UIParent)
  b:SetSize(52, 52)
  b:SetMovable(true)
  b:SetClampedToScreen(true)
  local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetTexture(Q.MEDIA .. "disc")
  bg:SetVertexColor(T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.96); T.Skin(bg, T.c.bg)
  b.dots = {}
  for i = 1, DOTS do
    local d, a = b:CreateTexture(nil, "ARTWORK"), (i - 1) / DOTS * 2 * math.pi
    d:SetSize(5, 5); d:SetTexture(Q.MEDIA .. "disc")
    d:SetPoint("CENTER", math.sin(a) * 22, math.cos(a) * 22)
    b.dots[i] = d
  end
  b.icon = b:CreateTexture(nil, "OVERLAY"); b.icon:SetSize(24, 24); b.icon:SetPoint("CENTER")
  b.text = T.Text(b, 12, T.c.accent, "OUTLINE"); b.text:SetPoint("TOP", b, "BOTTOM", 0, -2); b.text:SetJustifyH("CENTER"); b.text:SetWordWrap(false)
  wire(b)
  function b:Place()
    local at = TK.Cfg().round
    self:ClearAllPoints()
    if type(at) == "table" and at[1] then self:SetPoint(at[1], UIParent, at[1], at[2], at[3]) return end
    local l, t = guideAt()
    if l then self:SetPoint("TOPLEFT", UIParent, "TOPLEFT", l, t) else self:SetPoint("LEFT", 20, 100) end
  end
  function b:Start() self.moving = true; self:StartMoving() end
  function b:Stop()
    if not self.moving then return end
    self.moving = false
    self:StopMovingOrSizing()
    local p, _, _, x, y = self:GetPoint()
    TK.Cfg().round = { p, x, y }
    self:Place()
  end
  function b:Paint()
    local n = TK.Now(true)
    T.Pic(self.icon, n.icon, nil, true)
    self.text:SetText(n.dist or P.Paused() and L["Paused"] or "")
    local part = TK.Part()
    local lit = part and floor(max(0, min(1, part)) * DOTS + 0.5) or 0
    for i, d in ipairs(self.dots) do
      local c = i <= lit and T.c.accent or T.c.line
      d:SetVertexColor(c[1], c[2], c[3], 1)
    end
  end
  b:HookScript("OnHide", function(s) if s.moving then s:Stop() end end)
  return b
end
local MAKE = { edge = edge, line = line, round = round }
TK.MAKE, TK.Wire, TK.GuideAt, TK.Screen = MAKE, wire, guideAt, screen

-- ------------------------------------------------------------------ the quick look
local ROWS = 3
local function makePeek()
  peek = CreateFrame("Frame", "QuesticusTuckPeek", UIParent)
  peek:SetFrameStrata("HIGH")
  peek:SetClampedToScreen(true)
  peek:EnableMouse(true)
  peek:SetWidth(300)
  T.RFill(peek, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.97 }, 6)
  T.Border(peek, T.c.line, 6)
  peek.icon = peek:CreateTexture(nil, "ARTWORK"); peek.icon:SetSize(24, 24); peek.icon:SetPoint("TOPLEFT", 10, -10)
  peek.text = T.Text(peek, 13, T.c.text); peek.text:SetPoint("TOPLEFT", 44, -9); peek.text:SetWidth(246); peek.text:SetWordWrap(true)
  peek.sub = T.Text(peek, 11, T.c.dim); peek.sub:SetPoint("TOPLEFT", peek.text, "BOTTOMLEFT", 0, -3); peek.sub:SetWidth(246); peek.sub:SetWordWrap(true)
  peek.dist = T.Text(peek, 12, T.c.accent)
  peek.skip = T.Button(peek, "Skip", 58, 20)
  peek.skip:SetScript("OnClick", function() GD.SkipStep(); TK.Soon() end)
  peek.map = T.Button(peek, "Map", 58, 20)
  peek.map:SetScript("OnClick", function() GD.ShowOnMap() end)
  peek.open = T.Button(peek, "Open", 58, 20)
  peek.open.tip = "Bring the guide back"
  peek.open:SetScript("OnClick", function() GameTooltip:Hide(); Q:ShowGuide() end)
  peek.rows = {}
  for i = 1, ROWS do
    local r = CreateFrame("Frame", nil, peek)
    r:SetHeight(20)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(14, 14); r.icon:SetPoint("LEFT", 2, 0)
    r.no = T.Text(r, 11, T.c.dim); r.no:SetPoint("LEFT", 22, 0)
    r.text = T.Text(r, 11, T.c.text); r.text:SetPoint("LEFT", 42, 0); r.text:SetPoint("RIGHT", -2, 0); r.text:SetWordWrap(false)
    peek.rows[i] = r
  end
  local acc = 0
  peek:SetScript("OnUpdate", function(s, el)
    if s.lasts then
      s.lasts = s.lasts - el
      if s.lasts <= 0 then s.lasts = false end
    end
    local a = s.anchor
    if s:IsMouseOver() or a and a:IsShown() and a:IsMouseOver() then s.away = 0 else s.away = s.away + el end
    if not (a and a:IsShown()) or s.away > 0.4 and not s.lasts then s:Hide() return end
    acc = acc + el
    if acc < 0.5 then return end
    acc = 0
    TK.PaintPeek()
  end)
end
local function height(fs) local h = fs:GetStringHeight(); return type(h) == "number" and not Q.Secret(h) and h or 14 end
function TK.PaintPeek()
  local n = TK.Now()
  T.Pic(peek.icon, n.icon, 24, true)
  peek.text:SetText(n.text)
  local t = {}
  for _, l in ipairs(n.step and GD.ObjectiveLines(n.step) or {}) do if #t < 3 then t[#t + 1] = l end end
  peek.sub:SetText(table.concat(t, "\n"))
  peek.sub:SetShown(#t > 0)
  peek.dist:SetText(n.dist or "")
  local y = 9 + height(peek.text) + (#t > 0 and height(peek.sub) + 3 or 0) + 4
  peek.dist:ClearAllPoints(); peek.dist:SetPoint("TOPLEFT", 44, -y)
  y = y + (n.dist and 18 or 2)
  peek.skip:SetText(TK.SkipLabel(n.step))
  local hearth = n.step and n.step.type == "hearth"
  local x = 44
  for _, b in ipairs({ { peek.skip, TK.CanSkip(n.step) }, { peek.map, n.step and not hearth }, { peek.open, true } }) do
    b[1]:SetShown(b[2] and true or false)
    if b[2] then GD.Snug(b[1], 58); b[1]:ClearAllPoints(); b[1]:SetPoint("TOPLEFT", x, -y - 2); x = x + (b[1]:GetWidth() or 58) + 6 end
  end
  y = y + 32
  for i, r in ipairs(peek.rows) do
    local at = (GD.focus or 1) + i
    local s = n.step and P.steps[at]
    r:SetShown(s ~= nil)
    if s then
      r:ClearAllPoints(); r:SetPoint("TOPLEFT", 10, -y); r:SetPoint("TOPRIGHT", -10, -y)
      T.Pic(r.icon, GD.StepIcon(s), 14, true); r.no:SetText(at .. "."); r.text:SetText(GD.StepText(s, true))
      y = y + 20
    end
  end
  peek:SetHeight(y + 6)
end
-- next to the small thing; `lasts` = at least that many seconds, without the mouse
function TK.Peek(a, lasts)
  if a.run == true then return TK.RunPeek(a) end
  if not peek then makePeek() end
  peek.anchor, peek.away, peek.lasts = a, 0, lasts or false
  Q.T.Scale(peek, a:GetScale() or 1)
  local w = a == chips.line and max(260, a:GetWidth() or 300) or 300
  peek:SetWidth(w); peek.text:SetWidth(w - 54); peek.sub:SetWidth(w - 54)
  peek:ClearAllPoints()
  if a == chips.line then
    local b = a:GetBottom()
    if type(b) == "number" and not Q.Secret(b) and b < 190 then peek:SetPoint("BOTTOMLEFT", a, "TOPLEFT", 0, 3) else peek:SetPoint("TOPLEFT", a, "BOTTOMLEFT", 0, -3) end
  else
    local right = a.side == "right"
    if a ~= chips.edge then
      local l = a:GetLeft()
      right = type(l) == "number" and not Q.Secret(l) and l * (a:GetScale() or 1) > (screen()) / 2
    end
    if right then peek:SetPoint("TOPRIGHT", a, "TOPLEFT", -4, 0) else peek:SetPoint("TOPLEFT", a, "TOPRIGHT", 4, 0) end
  end
  TK.PaintPeek()
  peek:Show()
end

-- ------------------------------------------------------------------ on top of the quest tracker
local top
-- draws the route at the top of the tracker's list and returns its height (0 = the guide isn't tucked away there)
function TK.DrawTracker(body)
  if not TK.InTracker() then if top then top:Hide() end return 0 end
  if not top then
    top = CreateFrame("Button", "QuesticusTuckTracker", body)
    top:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local bg = T.RFill(top, { T.c.bg2[1], T.c.bg2[2], T.c.bg2[3], 0.9 }, 4); T.Skin(bg, T.c.bg2, nil, 0.9)
    top.head = T.Text(top, 12, T.c.gold); top.head:SetPoint("TOPLEFT", 6, -6); top.head:SetText(L["Your route"]); top.head:SetWordWrap(false)
    top.back = T.Button(top, "Pop out", 62, 18); top.back:SetPoint("TOPRIGHT", -4, -3)
    top.back.tip = "Bring the guide back"
    top.back:SetScript("OnClick", function() GameTooltip:Hide(); Q:ShowGuide() end)
    local tw = top.back.label:GetStringWidth()
    if type(tw) == "number" and not Q.Secret(tw) then top.back:SetWidth(max(62, min(110, tw + 16))) end
    top.head:SetPoint("RIGHT", top.back, "LEFT", -4, 0)
    top.rows = {}
    for i = 1, ROWS do
      local r = {}
      r.icon = top:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(14, 14)
      r.text = T.Text(top, 11, i == 1 and T.c.text or T.c.dim); r.text:SetWordWrap(false)
      top.rows[i] = r
    end
    top.dist = T.Text(top, 11, T.c.accent)
    top:SetScript("OnClick", function(s, btn) if btn == "RightButton" then TK.Menu(s) elseif TK.Now(true).step then GD.ShowOnMap() else Q:ShowGuide() end end)
    top:SetScript("OnEnter", function(s)
      GameTooltip:SetOwner(s, "ANCHOR_LEFT")
      local n = TK.Now()
      GameTooltip:AddLine(n.text, 1, 1, 1, true)
      for _, l in ipairs(n.step and GD.ObjectiveLines(n.step) or {}) do GameTooltip:AddLine(l, 0.8, 0.8, 0.8, true) end
      GameTooltip:AddLine(L["Click: on the map - right-click: more"], 0.6, 0.6, 0.6, true)
      GameTooltip:Show()
    end)
    top:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local acc = 0
    top:SetScript("OnUpdate", function(_, el)
      acc = acc + el
      if acc < 0.5 then return end
      acc = 0
      local n = TK.Now(true)
      -- (a distance came or went: the lines under it move; or another step was picked)
      if (n.dist ~= nil) ~= top.hasDist or n.text ~= top.said then Q.Tracker:Refresh() else top.dist:SetText(n.dist or "") end
    end)
  end
  local n, y = TK.Now(true), 26
  top.said = n.text
  for i, r in ipairs(top.rows) do
    local s = i > 1 and n.step and P.steps[(GD.focus or 1) + i - 1] or nil
    local show = i == 1 or s ~= nil
    r.icon:SetShown(show); r.text:SetShown(show)
    if show then
      r.icon:ClearAllPoints(); r.icon:SetPoint("TOPLEFT", 6, -y)
      r.text:ClearAllPoints(); r.text:SetPoint("TOPLEFT", 25, -y - 1); r.text:SetPoint("RIGHT", -4, 0)
      T.Pic(r.icon, i == 1 and n.icon or GD.StepIcon(s), 14, true)
      r.text:SetText(i == 1 and n.text or GD.StepText(s, true))
      y = y + 17
      if i == 1 then
        top.hasDist = n.dist ~= nil
        top.dist:SetShown(top.hasDist); top.dist:SetText(n.dist or "")
        if n.dist then top.dist:ClearAllPoints(); top.dist:SetPoint("TOPLEFT", 25, -y); y = y + 15 end
      end
    end
  end
  top:ClearAllPoints(); top:SetPoint("TOPLEFT", 0, 0); top:SetPoint("RIGHT", 0, 0); top:SetHeight(y + 4)
  top:Show()
  return y + 10
end

-- ------------------------------------------------------------------ away and back
local drawn                   -- the style on the screen now (nil = none)
function TK.Paint()
  -- (collection mode guides nobody: nothing of it on the screen, and it's back when that ends)
  local style = on and not (Q.CollectOnly and Q.CollectOnly()) and TK.Style() or nil
  for k, c in pairs(chips) do if k ~= style then c:Hide() end end
  if peek and peek:IsShown() and (not style or peek.anchor ~= chips[style]) then peek:Hide() end
  if TK.runPeek and TK.runPeek:IsShown() and (not style or TK.runPeek.anchor ~= chips[style]) then TK.runPeek:Hide() end
  if style and MAKE[style] then
    local c = chips[style]
    if not c then c = MAKE[style](); chips[style] = c end
    Q.T.Scale(c, Q.db.guide.scale or 1)
    if not (c.dragging or c.moving) then c:Place() end
    c:Paint()
    c:Show()
  end
  -- (the tracker draws its own part: told only when that comes or goes)
  local was = drawn
  drawn = style
  if (was == "tracker") ~= (style == "tracker") and Q.Tracker and Q.Tracker.Refresh then Q.Tracker:Refresh() end
  Q.Slide.Check()
end
function TK.Chip() return drawn and chips[drawn] or nil end
-- what stands for the guide on the screen: also its part of the quest tracker
function TK.Spot() return drawn == "tracker" and top or TK.Chip() end
function TK.Soon() if on then Q.Throttle("tuck", 0.15, function() if on then TK.Paint(); if peek and peek:IsShown() then TK.PaintPeek() end end end) end end

-- tucks the guide away; why = "fight" / "map" / "city" when it does so by itself
function TK.Tuck(why)
  if Q.CollectOnly and Q.CollectOnly() or not (Q.char and Q.char.surveyDone) then return false end
  if Q.Layout and Q.Layout.Active and Q.Layout:Active() then return false end
  -- (one that is only made now, at login, wasn't on the screen: it doesn't fly)
  local there = GD.Frame()
  local from = there and there:IsVisible() and Q.Slide.Rect(there) or nil
  local f = GD.Make()
  GD.tucking = true
  f:Hide()
  GD.tucking = nil
  on, own = true, why
  Q.db.guide.shown = true
  Q.db.guide.tucked = not why or nil
  GameTooltip:Hide()
  TK.Paint()
  Q.Slide.Tucked(from)
  return true
end
-- the guide is there again, or closed (Guide.lua calls this, whatever showed or closed it)
function TK.Gone()
  if not on and not Q.db.guide.tucked then return end
  on, own = false, nil
  Q.db.guide.tucked = nil
  TK.Paint()
end
-- the key, /qc tuck: away or back
function TK.Toggle()
  local f = GD.Frame()
  if f and f:IsShown() then TK.Tuck() else Q:ShowGuide() end
end
function TK.SetStyle(s)
  TK.Cfg().style = s
  TK.Paint()
end

-- ------------------------------------------------------------------ by itself
local function wanted(why)
  -- (the boss window is made for the fight: it stays)
  return now[why] and TK.Cfg().auto[why] == true and not (why == "fight" and Q.RunWindow and Q.RunWindow.shown)
end
function TK.When(why, is)
  is = is and true or false
  local was = now[why] or false
  now[why] = is
  if is and not was then TK.Check(why) elseif was and not is then TK.Check() end
end
-- why: it just began (or was just switched on in the options)
function TK.Check(why)
  if why and wanted(why) then
    local f = GD.Frame()
    if not on and f and f:IsShown() and Q.db.guide.shown and not Q.char.runLent then TK.Tuck(why) end
    return
  end
  if not (on and own) or Q.CollectOnly and Q.CollectOnly() then return end
  for _, w in ipairs(TK.AUTO) do if wanted(w) then own = w return end end
  Q:ShowGuide()
end
Q:On("PLAYER_REGEN_DISABLED", function() if TK.catcher then TK.catcher() end TK.When("fight", true) end)
Q:On("PLAYER_REGEN_ENABLED", function() TK.When("fight", false) end)
local function rest() TK.When("city", IsResting and IsResting() and true or false) end
Q:On("PLAYER_UPDATE_RESTING", rest)
Q:On("PLAYER_ENTERING_WORLD", function() Q.After(2, rest) end)
if WorldMapFrame and WorldMapFrame.HookScript then
  WorldMapFrame:HookScript("OnShow", function() TK.When("map", true) end)
  WorldMapFrame:HookScript("OnHide", function() TK.When("map", false) end)
end

-- ------------------------------------------------------------------ a new step: a quick look for 5 seconds
local last
local function sig(s) return s and (s.type or "") .. ":" .. table.concat(s.quests or {}, ",") .. ":" .. tostring(s.key or s.stop and s.stop.id or s.task and s.task.key or s.item or "") or "" end
Q:On("QC_PLAN_UPDATED", function()
  local k = sig(P.steps and P.steps[1])
  local new = last ~= nil and last ~= k and k ~= ""
  last = k
  TK.Soon()
  if new and on and own ~= "fight" and TK.Cfg().peek ~= false then
    local c = TK.Chip()
    if c and c:IsShown() and c.run ~= true and not (c.dragging or c.moving) and TK.Now(true).step then TK.Peek(c, 5) end
  end
end)
for _, e in ipairs({ "QC_QUESTS_CHANGED", "QC_LOOK", "QC_SETTINGS", "QC_RUN_CHANGED", "QC_TARGET_CHANGED" }) do Q:On(e, TK.Soon) end

-- ------------------------------------------------------------------ a key
local CMD = "QUESTICUS_TUCK"
_G["BINDING_NAME_" .. CMD] = "Tuck the guide away / bring it back"
-- (in your language once the language pack is there)
Q:On("PLAYER_LOGIN", function() _G["BINDING_NAME_" .. CMD] = L["Tuck the guide away / bring it back"] end)
function Questicus_Tuck() TK.Toggle() end
function TK.Key()
  local k = GetBindingKey and GetBindingKey(CMD)
  return k and (GetBindingText and GetBindingText(k) or k) or nil
end
-- waits for a key on button b; done(text) is told what to show
local MODS = { LSHIFT = 1, RSHIFT = 1, LCTRL = 1, RCTRL = 1, LALT = 1, RALT = 1, LMETA = 1, RMETA = 1, UNKNOWN = 1 }
function TK.CatchKey(b, done)
  if InCombatLockdown and InCombatLockdown() then done(L["Not in combat - try after the fight."]) return end
  if b.catching then b.catching(); return end
  local taken
  local function stop()
    b.catching = false
    TK.catcher = nil
    b:EnableKeyboard(false)
    b:SetScript("OnKeyDown", nil)
    done(nil)
  end
  b.catching = stop
  TK.catcher = stop
  b:EnableKeyboard(true)
  if b.SetPropagateKeyboardInput then b:SetPropagateKeyboardInput(false) end
  b:SetScript("OnKeyDown", function(_, key)
    if InCombatLockdown and InCombatLockdown() or key == "ESCAPE" then stop() return end
    if MODS[key] then return end
    local k = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
    local has = GetBindingAction and GetBindingAction(k) or ""
    if has ~= "" and has ~= CMD and taken ~= k then
      taken = k
      done(L("%s is already used for \"%s\". Press it again to use it here.", GetBindingText and GetBindingText(k) or k, GetBindingName and GetBindingName(has) or has))
      return
    end
    for _, old in ipairs({ GetBindingKey(CMD) }) do SetBinding(old) end
    SetBinding(k, CMD)
    if SaveBindings and GetCurrentBindingSet then SaveBindings(GetCurrentBindingSet()) end
    stop()
  end)
  done(L["Press a key... (Esc: leave it)"])
end

Q:Command("tuck", "tuck the guide away / bring it back; /qc tuck edge, line, round or tracker: how it looks tucked away", function(arg)
  local s = type(arg) == "string" and arg:lower():match("%a+")
  for _, e in ipairs(TK.STYLES) do if e[1] == s then TK.SetStyle(s); if not on then TK.Tuck() end return end end
  TK.Toggle()
end)
