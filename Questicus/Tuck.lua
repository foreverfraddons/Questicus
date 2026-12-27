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
  { "edge", "Edge tab", "A small tab at any edge of the screen: standing at the sides, lying at the top and bottom. Pull it off the edge and it's the round button." },
  { "line", "One line", "Rolls up where it stands: the step and how far it is." },
  { "round", "Round button", "A round button you can put anywhere. The ring is your farm, or your level. Drag it to an edge and it's the edge tab." },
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
  if not (Q.char and Q.char.surveyDone) then out.text = L["Pick how you want to level to start."]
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
-- they lie over everything but tooltips (user 2026-12-26: "Tucked in tabs should all sit ontop of everything, the top edge on currently hides
-- behind ellesmeres databar"). Set right after the frame is made: what is put in it later takes its layer and levels from it
TK.LAYER = "FULLSCREEN_DIALOG"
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
    Q.Modes.Items(out)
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

-- 1. a tab at any edge of the screen, or a round button anywhere: one piece with three looks (user 2026-12-26: "move this across the top and
-- bottom aswell and pull it off the edge for a button mode I can put anywhere, vertical horizontal and button mode should all have distinct
-- looks" ... "Moving it to each edge automatically snaps to the edge and uses its corresponding look")
local EW, EH = 42, 118                   -- standing, at the left or right
local LW, LH = 290, 38                   -- lying, at the top or bottom
local RD, DOTS = 52, 30                  -- the button; the farm (or your level) as a ring round it
local OUT = 5                            -- the rounded corners on the screen's side are past it
local SIDES = { left = "v", right = "v", top = "h", bottom = "h" }
local ANCHOR = { left = { "LEFT", "BOTTOMLEFT" }, right = { "RIGHT", "BOTTOMRIGHT" }, top = { "TOP", "TOPLEFT" }, bottom = { "BOTTOM", "BOTTOMLEFT" } }
-- the edge, and how far along it: 0 .. 1 from the bottom, or from the left
function TK.EdgeSpot()
  local e = TK.Cfg().edge
  if type(e) == "table" and type(e.at) == "number" then return SIDES[e.side] and e.side or "left", max(0, min(1, e.at)) end
  local l, t, r, w = guideAt()
  if not l then return "left", 0.6 end
  local _, h = screen()
  local s = Q.db.guide.scale or 1
  return (l + r) / 2 > w / 2 and "right" or "left", max(0, min(1, 1 + (t - EH / 2) * s / h))
end
-- which edge the mouse means: now = the edge it is at (nil: the button). Coming on is nearer than going off, and at a corner the other edge
-- has to be clearly nearer: it never flickers between two looks
local ON, OFF, TURN = 12, 30, 14
function TK.EdgeAt(x, y, now, s)
  local w, h = screen()
  local d = { left = x, right = w - x, bottom = y, top = h - y }
  local best = "left"
  for _, k in ipairs({ "right", "top", "bottom" }) do if d[k] < d[best] then best = k end end
  if now and d[best] > d[now] - TURN then best = now end
  local reach = now and (SIDES[now] == "v" and EW or LH) * s + OFF or RD / 2 * s + ON
  if d[best] > reach then return nil end
  return best
end
-- the mode on a tucked guide: its name, or its first letters; gold while something runs just for now
local function modeOn(fs, short)
  local name, now = Q.Modes.Label()
  fs:SetText(short and Q.Modes.Short(name) or name)
  local c = now and T.c.gold or T.c.dim
  fs:SetTextColor(c[1], c[2], c[3])
end
local function piece()
  local b = CreateFrame("Button", "QuesticusTuckEdge", UIParent)
  b:SetFrameStrata(TK.LAYER)
  b:SetSize(EW, EH)
  b.side, b.at, b.hang, b.face, b.hold = false, false, false, false, false
  local function card()
    local f = CreateFrame("Frame", nil, b)
    f:SetAllPoints(b)
    f:EnableMouse(false)
    f:Hide()
    return f
  end
  -- standing: the picture, the distance under it
  local v = card()
  T.RFill(v, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.96 }, 6)
  T.Border(v, T.c.line, 6)
  v.icon = v:CreateTexture(nil, "ARTWORK"); v.icon:SetSize(24, 24)
  v.text = T.Text(v, 11, T.c.accent); v.text:SetJustifyH("CENTER"); v.text:SetWordWrap(true)
  if v.text.SetMaxLines then v.text:SetMaxLines(3) end
  v.arrow = chevron(v, "right", 11)
  v.mode = T.Text(v, 11, T.c.dim); v.mode:SetJustifyH("CENTER"); v.mode:SetPoint("BOTTOM", v.arrow, "TOP", 0, 4); v.mode:SetWordWrap(false)
  -- lying: the picture, the step, the distance; the farm (or your level) as a line at its inner side
  local h = card()
  T.RFill(h, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.96 }, 6)
  T.Border(h, T.c.line, 6)
  h.icon = h:CreateTexture(nil, "ARTWORK"); h.icon:SetSize(20, 20)
  h.arrow = chevron(h, "down", 10)
  h.dist = T.Text(h, 12, T.c.accent); h.dist:SetWordWrap(false)
  h.mode = T.Text(h, 11, T.c.dim); h.mode:SetWordWrap(false); h.mode:SetPoint("RIGHT", h.dist, "LEFT", -8, 0)
  h.text = T.Text(h, 12, T.c.text); h.text:SetWordWrap(false)
  h.rest = h:CreateTexture(nil, "ARTWORK", nil, 1); h.rest:SetTexture(WHITE); h.rest:SetSize(LW - 16, 2); h.rest:SetVertexColor(T.c.line[1], T.c.line[2], T.c.line[3], 1); T.Skin(h.rest, T.c.line)
  h.part = h:CreateTexture(nil, "ARTWORK", nil, 2); h.part:SetTexture(WHITE); h.part:SetHeight(2); h.part:SetVertexColor(T.c.accent[1], T.c.accent[2], T.c.accent[3], 1); T.Skin(h.part, T.c.accent)
  h.part:SetPoint("LEFT", h.rest, "LEFT", 0, 0)
  -- the button: the picture in its ring, the distance under it
  local r = card()
  local bg = r:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetTexture(Q.MEDIA .. "disc")
  bg:SetVertexColor(T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.96); T.Skin(bg, T.c.bg)
  r.dots = {}
  for i = 1, DOTS do
    local d, a = r:CreateTexture(nil, "ARTWORK"), (i - 1) / DOTS * 2 * math.pi
    d:SetSize(5, 5); d:SetTexture(Q.MEDIA .. "disc")
    d:SetPoint("CENTER", math.sin(a) * 22, math.cos(a) * 22)
    r.dots[i] = d
  end
  r.icon = r:CreateTexture(nil, "OVERLAY"); r.icon:SetSize(24, 24); r.icon:SetPoint("CENTER")
  r.text = T.Text(r, 12, T.c.accent, "OUTLINE"); r.text:SetPoint("TOP", r, "BOTTOM", 0, -2); r.text:SetJustifyH("CENTER"); r.text:SetWordWrap(false)
  b.v, b.h, b.r = v, h, r
  wire(b)
  function b:Look(face)
    if self.face == face then return end
    self.face = face
    v:SetShown(face == "v"); h:SetShown(face == "h"); r:SetShown(face == "r")
    if face == "v" then self:SetSize(EW, EH) elseif face == "h" then self:SetSize(LW, LH) else self:SetSize(RD, RD) end
    -- (a tab is a little past its edge)
    self:SetClampedToScreen(face == "r")
    self:Paint()
  end
  -- at an edge; at = how far along it
  function b:Edge(side, at)
    local lying = SIDES[side] == "h"
    self:Look(lying and "h" or "v")
    local sw, sh = screen()
    local s = self:GetScale() or 1
    local a = ANCHOR[side]
    self:ClearAllPoints()
    if lying then
      local x = max(LW / 2, min(sw / s - LW / 2, at * sw / s))
      self:SetPoint(a[1], UIParent, a[2], x, side == "top" and OUT or -OUT)
    else
      local y = max(EH / 2, min(sh / s - EH / 2, at * sh / s))
      self:SetPoint(a[1], UIParent, a[2], side == "right" and OUT or -OUT, y)
    end
    if self.side ~= side then
      if lying then
        local y = side == "top" and -OUT / 2 or OUT / 2
        h.icon:ClearAllPoints(); h.icon:SetPoint("LEFT", 10, y)
        h.arrow:ClearAllPoints(); h.arrow:SetPoint("RIGHT", -10, y); h.arrow:Turn(side == "top" and "down" or "up")
        h.dist:ClearAllPoints(); h.dist:SetPoint("RIGHT", -28, y)
        h.text:ClearAllPoints(); h.text:SetPoint("LEFT", 37, y); h.text:SetPoint("RIGHT", h.mode, "LEFT", -8, 0)
        h.rest:ClearAllPoints(); h.rest:SetPoint(side == "top" and "BOTTOM" or "TOP", 0, side == "top" and 2 or -2)
      else
        local right = side == "right"
        local dx = right and -2 or 2
        v.icon:ClearAllPoints(); v.icon:SetPoint("TOP", dx, -10)
        v.arrow:ClearAllPoints(); v.arrow:SetPoint("BOTTOM", dx, 9); v.arrow:Turn(right and "left" or "right")
        v.text:ClearAllPoints(); v.text:SetPoint("TOPLEFT", right and 1 or 5, -42); v.text:SetPoint("TOPRIGHT", right and -5 or -1, -42)
      end
    end
    -- (hang: the big window goes under or over it - Slide.lua)
    self.side, self.at, self.hang = side, at, lying and side or false
  end
  function b:Free() self:Look("r"); self.side, self.at, self.hang = false, false, false end
  function b:Place()
    if TK.Style() ~= "round" then self:Edge(TK.EdgeSpot()) return end
    self:Free()
    local at = TK.Cfg().round
    if type(at) == "table" and at[1] then T.PlaceAt(self, at) return end
    local l, t = guideAt()
    self:ClearAllPoints()
    if l then self:SetPoint("TOPLEFT", UIParent, "TOPLEFT", l, t) else self:SetPoint("LEFT", UIParent, "LEFT", 20, 100) end
  end
  local function mouse()
    if not GetCursorPosition then return nil end
    local x, y = GetCursorPosition()
    local k = UIParent:GetEffectiveScale() or 1
    if type(x) ~= "number" or type(y) ~= "number" or Q.Secret(x) or Q.Secret(y) then return nil end
    return x / k, y / k
  end
  function b:Start()
    local x, y = mouse()
    if not x then return end
    self.dragging = true
    -- (the button stays under your hand where you took it)
    local at = self.face == "r" and Q.Slide.Rect(self)
    self.hold = { x = at and at.l + at.w / 2 - x or 0, y = at and at.t - at.h / 2 - y or 0, style = TK.Picked(), up = 0 }
    Q.Slide.Let()
  end
  function b:Drag()
    local x, y = mouse()
    local d = self.hold
    if not x or not d then return end
    -- (let go, and nobody said so)
    if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
      d.up = d.up + 1
      if d.up > 2 then self:Stop(true) end
      return
    end
    d.up = 0
    local s = self:GetScale() or 1
    local sw, sh = screen()
    local side = TK.EdgeAt(x, y, self.side or nil, s)
    local turned = side ~= (self.side or nil)
    local from = turned and Q.Slide.Rect(self)
    local cfg = TK.Cfg()
    if side then
      -- (your pick follows what it is; the tab that stands in for the quest tracker's part is no pick)
      if cfg.style == "round" then cfg.style = d.style ~= "round" and d.style or "edge" end
      d.x, d.y = 0, 0
      self:Edge(side, max(0, min(1, SIDES[side] == "h" and x / sw or y / sh)))
      cfg.edge = { side = self.side, at = self.at }
    else
      cfg.style = "round"
      self:Free()
      local half = RD / 2 * s
      local cx, cy = max(half, min(sw - half, x + d.x)), max(half, min(sh - half, y + d.y))
      cfg.round = { "CENTER", (cx - sw / 2) / s, (cy - sh / 2) / s }
      T.PlaceAt(self, cfg.round)
    end
    if turned and self:IsVisible() then Q.Slide.Morph(self, from) end
  end
  -- late: the button went up some time ago, the mouse is somewhere else by now
  function b:Stop(late)
    if not self.dragging then return end
    if not late and self:IsVisible() and not (IsMouseButtonDown and self.hold and self.hold.up > 0) then self:Drag() end
    self.dragging, self.hold = false, false
    Q.Slide.Moved()
    -- (the pick in the options says it)
    if Q.Hub and Q.Hub.Soon then Q.Hub.Soon() end
  end
  function b:Paint()
    local n = TK.Now(true)
    local far = n.dist or P.Paused() and L["Paused"] or ""
    local part = self.face ~= "v" and TK.Part() or nil
    part = part and max(0, min(1, part))
    if self.face == "v" then
      T.Pic(v.icon, n.icon, nil, true)
      v.text:SetText(far)
      modeOn(v.mode, true)
    elseif self.face == "h" then
      T.Pic(h.icon, n.icon, nil, true)
      h.text:SetText(n.text); h.dist:SetText(n.dist or ""); modeOn(h.mode)
      h.rest:SetShown(part ~= nil); h.part:SetShown(part ~= nil and part > 0.004)
      h.part:SetWidth(max(1, (LW - 16) * (part or 0)))
    elseif self.face == "r" then
      T.Pic(r.icon, n.icon, nil, true)
      r.text:SetText(far)
      local lit = floor((part or 0) * DOTS + 0.5)
      local now = Q.Modes.Now() ~= nil
      for i, d in ipairs(r.dots) do
        -- (gold: something runs just for now)
        local c = now and T.c.gold or i <= lit and T.c.accent or T.c.line
        local k = now and i > lit and 0.5 or 1
        d:SetVertexColor(c[1] * k, c[2] * k, c[3] * k, 1)
      end
    end
  end
  return b
end
-- (one piece for both picks)
local function tab() local b = chips.edge or chips.round or piece(); chips.edge, chips.round = b, b; return b end

-- 2. one line, where the guide stands (drag it: the guide moves with it)
local function line()
  local b = CreateFrame("Button", "QuesticusTuckLine", UIParent)
  b:SetFrameStrata(TK.LAYER)
  b:SetHeight(30)
  b:SetMovable(true)
  b:SetClampedToScreen(true)
  T.RFill(b, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.96 }, 6)
  T.Border(b, T.c.line, 6)
  b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(18, 18); b.icon:SetPoint("LEFT", 9, 0)
  b.arrow = chevron(b, "down", 10); b.arrow:SetPoint("RIGHT", -9, 0)
  b.dist = T.Text(b, 12, T.c.accent); b.dist:SetPoint("RIGHT", -26, 0)
  b.mode = T.Text(b, 11, T.c.dim); b.mode:SetPoint("RIGHT", b.dist, "LEFT", -8, 0); b.mode:SetWordWrap(false)
  b.text = T.Text(b, 12, T.c.text); b.text:SetPoint("LEFT", 34, 0); b.text:SetPoint("RIGHT", b.mode, "LEFT", -8, 0); b.text:SetWordWrap(false)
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
    Q.Slide.Moved()
  end
  function b:Paint()
    local n = TK.Now(true)
    T.Pic(self.icon, n.icon, nil, true)
    self.text:SetText(n.text)
    self.dist:SetText(n.dist or "")
    modeOn(self.mode, (self:GetWidth() or 330) < 300)
  end
  b:HookScript("OnHide", function(s) if s.moving then s:Stop() end end)
  return b
end

local MAKE = { edge = tab, line = line, round = tab }
TK.MAKE, TK.Wire, TK.GuideAt, TK.Screen = MAKE, wire, guideAt, screen

-- ------------------------------------------------------------------ the quick look
local ROWS = 3
local function makePeek()
  peek = CreateFrame("Frame", "QuesticusTuckPeek", UIParent)
  peek:SetFrameStrata(TK.LAYER); peek:SetFrameLevel(60)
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
  elseif a.hang then
    -- (under it at the top, over it at the bottom)
    if a.hang == "top" then peek:SetPoint("TOP", a, "BOTTOM", 0, -4) else peek:SetPoint("BOTTOM", a, "TOP", 0, 4) end
  else
    local right = a.side == "right"
    if not a.side then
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
  for _, c in pairs(chips) do if c ~= chips[style or ""] then c:Hide() end end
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
  Q.Slide.Moved()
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
  WorldMapFrame:HookScript("OnShow", function() if not Q.off then TK.When("map", true) end end)
  WorldMapFrame:HookScript("OnHide", function() if not Q.off then TK.When("map", false) end end)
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
function Questicus_Tuck() if not Q.off then TK.Toggle() end end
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
