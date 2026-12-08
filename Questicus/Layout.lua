-- Questicus layout mode (Options > General / Look: "Edit layout and look"; /qc layout).
-- Everything Questicus keeps on the screen - the guide, the arrow, the quest tracker, the pop-ups,
-- the boss tracker - shows as a box you can drag about on a grid, with a grip in its bottom right corner
-- to resize it. The real thing shows under its box (the arrow with an example on it) and follows the box
-- while you drag or resize it. Click a box: that thing's own settings open beside it and change it while
-- you watch. A small panel holds the grid switches, "Reset" and "Done". The same layout mode as
-- EyeKneed's and EverArrow's.
local Q = Questicus
local T = Q.T
local L = Q.L
local LM = {}
Q.Layout = LM

local movers, grid, panel = {}, nil, nil
local active = false
local function look() return T.Look() end
local function trk() return Q.Tracker and Q.Tracker.cfg and Q.Tracker.cfg() or (Q.db.tracker or {}) end

-- ------------------------------------------------------------------ what can be moved
-- store() = the table holding .at ({ point, x, y }; nil = where it starts) and the size (store()[scaleKey]);
-- size() = its size at scale 1; frame() = the real thing (nil until it has been shown once)
local function frameSize(name, w, h)
  return function()
    local f = _G[name]
    local fw, fh = f and f:GetWidth(), f and f:GetHeight()
    if type(fw) == "number" and fw > 10 and type(fh) == "number" and fh > 10 then return fw, fh end
    return w, h
  end
end
local ELEMS = {
  { key = "guide", label = "Guide", point = "CENTER", x = 0, y = 0, min = 0.6, max = 1.8,
    store = function() return Q.db.guide end, scaleKey = "scale",
    size = frameSize("QuesticusGuide", 340, 200), frame = function() return _G.QuesticusGuide end, preview = true },
  { key = "arrow", label = "Arrow", point = "TOP", x = 0, y = -140, min = 0.6, max = 2.5,
    store = function() return Q.db.arrow end, scaleKey = "scale",
    size = function() return 64, 64 end, frame = function() return _G.QuesticusArrow end, preview = true },
  { key = "headsup", label = "Heads up", point = "TOP", x = 0, y = -215, min = 0.6, max = 2,
    store = function() return Q.Arrow.HudCfg() end, scaleKey = "scale",
    size = frameSize("QuesticusHeadsUp", 260, 60), frame = function() return Q.Arrow.BuildHud() end, preview = true },
  { key = "tracker", label = "Quest tracker", point = "RIGHT", x = -40, y = 60, min = 0.6, max = 1.6,
    store = trk, scaleKey = "scale",
    size = frameSize("QuesticusTracker", 260, 200), frame = function() return _G.QuesticusTracker end, preview = true },
  { key = "popups", label = "Pop-ups", point = "TOP", x = 0, y = -190,
    store = function() return Q.db.popups end,
    size = function() return 300, 56 end, frame = function() return _G.QuesticusPopupAnchor end,
    note = "Quest item and objective pop-ups show here, one under the other." },
  { key = "bosses", label = "Boss tracker", point = "CENTER", x = 0, y = 0,
    store = function() Q.db.bossWin = Q.db.bossWin or {}; return Q.db.bossWin end,
    size = frameSize("QuesticusBosses", 300, 120), frame = function() return _G.QuesticusBosses end,
    note = "Opens by itself inside a dungeon." },
}
LM.ELEMS = ELEMS
local BY = {}
for _, e in ipairs(ELEMS) do BY[e.key] = e end
local function scaleOf(e) return e.scaleKey and (e.store()[e.scaleKey] or 1) or 1 end
local function setScale(e, s) if e.scaleKey then e.store()[e.scaleKey] = s end end
local function spot(e) return e.store().at end
local function setSpot(e, v) e.store().at = v end

-- the saved spot and size onto the real frame
local function plainApply(e)
  local f = e.frame()
  if not f then return end
  pcall(function()
    f:SetScale(scaleOf(e))
    f:ClearAllPoints()
    local at = spot(e)
    if at then f:SetPoint(at[1], UIParent, at[1], at[2], at[3])
    else f:SetPoint(e.point, UIParent, e.point, e.x, e.y) end
  end)
  if e.key == "tracker" and spot(e) and Q.Tracker and Q.Tracker.PinTop then pcall(Q.Tracker.PinTop, Q.Tracker) end
  if e.key == "guide" and spot(e) then f.ccOwnSpot = true; f.__fromDock = nil end
end
-- while the mode is on the real thing rides on its box (same size, same scale), so it moves and grows with it
local function attach(e)
  if not e.preview then return end
  local f, m = e.frame(), movers[e.key]
  if not (f and m and m:IsShown() and f:IsShown()) then return end
  pcall(function()
    f:SetScale(scaleOf(e))
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", m, "TOPLEFT", 0, 0)
  end)
end
-- (Ellesmere.lua: EllesmereUI's Unlock Mode moves these same things)
LM.ScaleOf, LM.SetScale, LM.Spot, LM.SetSpot, LM.Apply = scaleOf, setScale, spot, setSpot, plainApply
local function applyTo(e)
  if active and not LM.leaving and LM.previewing and e.preview then attach(e) else plainApply(e) end
end

-- ------------------------------------------------------------------ the grid
local function drawGrid()
  if not grid then
    grid = CreateFrame("Frame", "QuesticusLayoutGrid", UIParent)
    grid:SetAllPoints(UIParent)
    grid:SetFrameStrata("BACKGROUND")
    grid.lines = {}
  end
  for _, t in ipairs(grid.lines) do t:Hide() end
  if not (active and look().grid ~= false) then grid:Hide() return end
  local g = math.max(8, look().gridSize or 32)
  local w, h = UIParent:GetWidth() or 1600, UIParent:GetHeight() or 900
  local n = 0
  local function line(vertical, off, strong)
    n = n + 1
    local t = grid.lines[n]
    if not t then t = grid:CreateTexture(nil, "BACKGROUND"); grid.lines[n] = t end
    t:ClearAllPoints()
    t:SetColorTexture(1, 1, 1, strong and 0.32 or 0.1)
    if vertical then t:SetSize(1, h); t:SetPoint("TOP", UIParent, "TOP", off, 0)
    else t:SetSize(w, 1); t:SetPoint("LEFT", UIParent, "LEFT", 0, off) end
    t:Show()
  end
  -- (from the middle of the screen outwards, the two middle lines stronger)
  for off = 0, w / 2, g do line(true, off, off == 0); if off > 0 then line(true, -off) end end
  for off = 0, h / 2, g do line(false, off, off == 0); if off > 0 then line(false, -off) end end
  grid:Show()
end
local function snap(v, mid)
  if not look().snap then return v end
  local g = math.max(8, look().gridSize or 32)
  return mid + math.floor((v - mid) / g + 0.5) * g
end

-- ------------------------------------------------------------------ the boxes
local function paintMover(m)
  local e = m.elem
  local w, h = e.size()
  m:SetSize(w, h)
  m:SetScale(scaleOf(e))
  m.label:SetText(L[e.label])
  m.pct:SetText(e.scaleKey and (math.floor(scaleOf(e) * 100 + 0.5) .. "%") or "")
end
local function placeMover(m)
  local e = m.elem
  paintMover(m)
  m:ClearAllPoints()
  local at = spot(e)
  if at then m:SetPoint(at[1], UIParent, at[1], at[2], at[3])
  else m:SetPoint(e.point, UIParent, e.point, e.x, e.y) end
end
-- the box's top left corner in UIParent units
local function corner(m)
  local s = m:GetEffectiveScale() / UIParent:GetEffectiveScale()
  return (m:GetLeft() or 0) * s, (m:GetTop() or 0) * s
end
-- keep it where it is (snapped), as { "TOPLEFT", x, y } in its own scale
local function storeSpot(m)
  local e = m.elem
  local left, top = corner(m)
  local sw, sh = UIParent:GetWidth() or 1600, UIParent:GetHeight() or 900
  left, top = snap(left, sw / 2), snap(top, sh / 2)
  local sc = scaleOf(e)
  setSpot(e, { "TOPLEFT", left / sc, (top - sh) / sc })
  placeMover(m)
  applyTo(e)
end
LM.StoreSpot = storeSpot

local EDGE = { 0.25, 0.82, 0.79 }
local function makeMover(e)
  local m = CreateFrame("Button", "QuesticusMover_" .. e.key, UIParent)
  m.elem = e
  m:SetFrameStrata("FULLSCREEN")      -- (over the real things shown under the boxes)
  m:SetMovable(true)
  m:EnableMouse(true)
  m:SetClampedToScreen(true)
  m:RegisterForDrag("LeftButton")
  m:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  m.fill = m:CreateTexture(nil, "BACKGROUND")
  m.fill:SetAllPoints()
  m.fill:SetColorTexture(EDGE[1], EDGE[2], EDGE[3], e.preview and 0.08 or 0.22)
  m.edges = {}
  for i, p in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 2 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 2 },
    { "TOPLEFT", "BOTTOMLEFT", 2, nil }, { "TOPRIGHT", "BOTTOMRIGHT", 2, nil } }) do
    local t = m:CreateTexture(nil, "BORDER")
    t:SetColorTexture(EDGE[1], EDGE[2], EDGE[3], 0.95)
    t:SetPoint(p[1]); t:SetPoint(p[2])
    if p[3] then t:SetWidth(p[3]) else t:SetHeight(p[4]) end
    m.edges[i] = t
  end
  m.label = m:CreateFontString(nil, "OVERLAY")
  m.label:SetFont(T.FONT, 12, "OUTLINE")
  m.label:SetPoint("BOTTOMLEFT", m, "TOPLEFT", 1, 3)
  m.label:SetTextColor(1, 1, 1)
  m.pct = m:CreateFontString(nil, "OVERLAY")
  m.pct:SetFont(T.FONT, 10, "OUTLINE")
  m.pct:SetPoint("LEFT", m.label, "RIGHT", 6, 0)
  m.pct:SetTextColor(1, 0.85, 0.3)
  m:SetScript("OnDragStart", function(s) if not s.sizing then s:StartMoving() end end)
  m:SetScript("OnDragStop", function(s) s:StopMovingOrSizing(); storeSpot(s) end)
  m:SetScript("OnClick", function(s, button)
    if button == "RightButton" then return end
    LM:Options(s.elem.key)
  end)
  m:SetScript("OnEnter", function(s)
    GameTooltip:SetOwner(s, "ANCHOR_TOP")
    GameTooltip:AddLine(L[s.elem.label], 1, 0.82, 0)
    GameTooltip:AddLine(L["Click: its settings"], 1, 1, 1)
    GameTooltip:AddLine(L["Drag: move it"], 1, 1, 1)
    if s.elem.scaleKey then GameTooltip:AddLine(L["Drag the corner: resize it"], 1, 1, 1) end
    if s.elem.note then GameTooltip:AddLine(L[s.elem.note], 0.7, 0.7, 0.7, true) end
    GameTooltip:Show()
  end)
  m:SetScript("OnLeave", function() GameTooltip:Hide() end)
  if e.scaleKey then
    -- the grip: drag it to resize (the top left corner stays put)
    local g = CreateFrame("Button", nil, m)
    m.grip = g
    g:SetSize(18, 18)
    g:SetPoint("BOTTOMRIGHT", 1, -1)
    g:SetFrameLevel((m:GetFrameLevel() or 1) + 5)
    g.tex = g:CreateTexture(nil, "OVERLAY")
    g.tex:SetAllPoints()
    g.tex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    g.hl = g:CreateTexture(nil, "HIGHLIGHT")
    g.hl:SetAllPoints()
    g.hl:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    g:SetScript("OnMouseDown", function(s)
      m.sizing = true
      local left, top = corner(m)
      local cx, cy = GetCursorPosition()
      local us = UIParent:GetEffectiveScale()
      s.left, s.top, s.s0 = left, top, scaleOf(e)
      s.d0 = math.max(20, math.sqrt((cx / us - left) ^ 2 + (cy / us - top) ^ 2))
      s:SetScript("OnUpdate", function(self)
        local x, y = GetCursorPosition()
        local d = math.sqrt((x / us - self.left) ^ 2 + (y / us - self.top) ^ 2)
        local sc = math.max(e.min, math.min(e.max, self.s0 * d / self.d0))
        sc = math.floor(sc * 20 + 0.5) / 20                       -- (steps of 5%)
        if sc ~= scaleOf(e) then
          setScale(e, sc)
          local sh = UIParent:GetHeight() or 900
          setSpot(e, { "TOPLEFT", self.left / sc, (self.top - sh) / sc })
          placeMover(m)
          attach(e)
        end
      end)
    end)
    g:SetScript("OnMouseUp", function(s)
      s:SetScript("OnUpdate", nil)
      m.sizing = nil
      applyTo(e)
      LM:Replace()
      LM:RefreshOptions()
    end)
  end
  movers[e.key] = m
  return m
end

-- ------------------------------------------------------------------ the settings of one thing (click its box)
local optWin, optOpen = {}, nil
local function changed() T.Apply(); LM:Refresh(); LM:RefreshOptions() end
local function form(win, width)
  local F = { y = -34, upd = {} }
  local function track(o) if o and o.Refresh then F.upd[#F.upd + 1] = function() o:Refresh() end end return o end
  function F.head(text)
    F.y = F.y - 2
    local h = T.Text(win, 12, T.c.gold)
    h:SetPoint("TOPLEFT", 14, F.y)
    h:SetText(L[text])
    F.y = F.y - 20
  end
  function F.check(text, get, set, tip)
    local b = T.Check(win, text, get, function(v) set(v); changed() end, tip)
    b:SetPoint("TOPLEFT", 14, F.y)
    b:SetWidth(width - 28)
    track(b)
    F.y = F.y - 22
  end
  function F.slider(text, lo, hi, step, get, set, fmt)
    local l = T.Text(win, 11)
    l:SetPoint("TOPLEFT", 14, F.y - 2)
    l:SetText(L[text])
    local s = T.Slider(win, lo, hi, step, get, function(v) set(v); changed() end, fmt, width - 170)
    s:SetPoint("TOPLEFT", 112, F.y)
    F.upd[#F.upd + 1] = s.Refresh
    F.y = F.y - 26
  end
  function F.seg(text, opts, get, set, w)
    local l = T.Text(win, 11)
    l:SetPoint("TOPLEFT", 14, F.y - 2)
    l:SetText(L[text])
    F.y = F.y - 18
    local s = T.Segments(win, opts, get, function(v) set(v); changed() end, w)
    s:SetPoint("TOPLEFT", 14, F.y)
    F.upd[#F.upd + 1] = s.Refresh
    F.y = F.y - 30
  end
  function F.button(text, fn, tip)
    local b = T.Button(win, text, width - 28, 22)
    b:SetPoint("TOPLEFT", 14, F.y)
    b.tip = tip
    b:SetScript("OnClick", function() fn(); changed() end)
    F.y = F.y - 28
  end
  function F.note(text, lines)
    local n = T.Text(win, 10, T.c.dim)
    n:SetPoint("TOPLEFT", 14, F.y)
    n:SetWidth(width - 28)
    n:SetJustifyH("LEFT")
    n:SetText(L[text])
    F.y = F.y - (lines or 1) * 13 - 6
  end
  function F.done() win:SetHeight(-F.y + 8) end
  win.updaters = F.upd
  return F
end
local function optWindow(key, title, width)
  local w = T.Window("QuesticusLayout_" .. key, width, 100, title, nil)
  w:SetFrameStrata("FULLSCREEN_DIALOG")
  w:SetScript("OnHide", function() if optOpen == key then optOpen = nil; LM:Select(nil) end end)
  return w, form(w, width)
end
local function pct(v) return ("%d%%"):format(math.floor(v * 100 + 0.5)) end
local function lookRows(F)
  local themes, borders = {}, {}
  for i, t in ipairs(T.THEMES) do themes[i] = { t[1], t[2], t[3] } end
  for i, b in ipairs(T.BORDERS) do borders[i] = { b[1], b[2] } end
  F.seg("Theme", themes, function() return look().theme or "classic" end, function(v) look().theme = v end, 56)
  F.seg("Borders", borders, function() return look().border or "theme" end, function(v) look().border = v end, 70)
  F.seg("Corners", { { false, "Rounded" }, { true, "Square" } }, function() return look().square and true or false end,
    function(v) look().square = v end, 100)
  F.slider("Transparency", 0, 0.8, 0.05, function() return 1 - (look().alpha or 1) end, function(v) look().alpha = 1 - v end)
end
local BUILD = {}
BUILD.guide = function()
  local w, F = optWindow("guide", "Guide", 330)
  local g = Q.db.guide
  F.slider("Size", 0.6, 1.8, 0.05, function() return g.scale or 1 end, function(v) g.scale = v end, pct)
  F.check("Lock it in place", function() return g.locked end, function(v) g.locked = v end)
  F.head("Look - for all of Questicus' windows")
  lookRows(F)
  F.button("Colours of your own...", function() LM:Leave(); Q:ShowOptions("Look") end,
    "Pick any colour on the colour wheel (Options > Look).")
  F.button("Reset the guide", function() g.scale, g.at = 1, nil; LM:Replace() end)
  F.done()
  return w
end
BUILD.arrow = function()
  local w, F = optWindow("arrow", "Arrow", 330)
  local a = Q.db.arrow
  F.head("Shape")
  w.shapes = {}
  for i, name in ipairs(Q.Arrow.SHAPES) do
    local b = CreateFrame("Button", nil, w)
    b:SetSize(46, 46)
    b:SetPoint("TOPLEFT", 14 + (i - 1) * 60, F.y)
    T.RFill(b, T.c.bg2, 6)
    T.Border(b, T.c.line, 6)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetTexture(Q.Arrow.Art(i))
    b.tex:SetSize(34, 34)
    b.tex:SetPoint("CENTER")
    b:SetScript("OnClick", function() a.style = i; Q.Arrow:Refresh(); changed() end)
    b:SetScript("OnEnter", function(s) GameTooltip:SetOwner(s, "ANCHOR_TOP"); GameTooltip:SetText(L[name], 1, 1, 1); GameTooltip:Show() end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    w.shapes[i] = b
  end
  w.updaters[#w.updaters + 1] = function()
    for i, b in ipairs(w.shapes) do
      local on = (a.style or 1) == i
      local c = on and T.c.accent or T.c.line
      T.SetBorderColor(b, c[1], c[2], c[3], on and 1 or (c[4] or 1))
      b.tex:SetVertexColor(Q.Arrow.Tint(0))
    end
  end
  F.y = F.y - 54
  local colors = {}
  for i, c in ipairs(Q.Arrow.COLORS) do colors[i] = { c[1], c[2] } end
  F.seg("Colour", colors, function() return a.colorMode or "direction" end, function(v) a.colorMode = v; Q.Arrow:Refresh() end, 96)
  local sw = T.Swatch(w, "My colour", function() return a.color or { 0.3, 1, 0.45 } end, function(r, g, b)
    a.color, a.colorMode = { r, g, b }, "mine"
    Q.Arrow:Refresh(); LM:RefreshOptions()
  end, function() a.color = nil; Q.Arrow:Refresh() end, 200, function()
    local pc, pm = a.color, a.colorMode
    return function() a.color, a.colorMode = pc, pm; Q.Arrow:Refresh(); LM:RefreshOptions() end
  end)
  sw:SetPoint("TOPLEFT", 14, F.y)
  w.updaters[#w.updaters + 1] = function() sw:Refresh() end
  F.y = F.y - 28
  F.slider("Size", 0.6, 2.5, 0.05, function() return a.scale or 1 end, function(v) a.scale = v; Q.Arrow:Refresh() end, pct)
  F.check("Show the arrow", function() return a.shown end, function(v) a.shown = v; Q.Arrow:Refresh() end)
  F.check("Lock it in place", function() return a.locked end, function(v) a.locked = v end)
  F.button("Reset the arrow", function()
    a.style, a.colorMode, a.color, a.scale, a.at = 1, "direction", nil, 1, nil
    Q.Arrow:Refresh(); LM:Replace()
  end)
  F.done()
  return w
end
BUILD.headsup = function()
  local w, F = optWindow("headsup", "Heads up", 300)
  local h = Q.Arrow.HudCfg()
  local function upd() Q.Arrow:Refresh(); LM:Refresh() end
  F.note("What the arrow says, in a window of its own: move it and choose what it shows.", 2)
  F.check("Show the heads up", function() return h.shown end, function(v) h.shown = v; upd() end)
  F.check("Step icon (the skull when its mob is in view)", function() return h.icon end, function(v) h.icon = v; upd() end)
  F.check("Where the arrow points", function() return h.title end, function(v) h.title = v; upd() end)
  F.check("Distance", function() return h.dist end, function(v) h.dist = v; upd() end)
  F.check("The step", function() return h.step end, function(v) h.step = v; upd() end)
  F.check("Objectives", function() return h.objectives end, function(v) h.objectives = v; upd() end)
  F.slider("Size", 0.6, 2, 0.05, function() return h.scale or 1 end, function(v) h.scale = v; upd() end, pct)
  F.check("Lock it in place", function() return h.locked end, function(v) h.locked = v end)
  F.button("Reset the heads up", function() h.scale, h.at = 1, nil; Q.Arrow:Refresh(); LM:Replace() end)
  F.done()
  return w
end
BUILD.tracker = function()
  local w, F = optWindow("tracker", "Quest tracker", 330)
  F.slider("Size", 0.6, 1.6, 0.05, function() return trk().scale or 1 end, function(v) trk().scale = v end, pct)
  F.slider("Width", 180, 600, 10, function() return trk().width or 260 end,
    function(v) trk().width = v; if Q.Tracker then Q.Tracker:Refresh() end end, function(v) return ("%d"):format(v) end)
  F.slider("Background", 0.1, 1, 0.05, function() return trk().alpha or 0.85 end,
    function(v) trk().alpha = v; if Q.Tracker then Q.Tracker:Refresh() end end, pct)
  F.check("Show the quest tracker", function() return trk().on end, function(v) trk().on = v; if Q.Tracker then Q.Tracker:Refresh() end end)
  F.check("Lock it in place", function() return trk().locked end, function(v) trk().locked = v end)
  F.button("More tracker settings...", function() if Q.Tracker and Q.Tracker.Settings then Q.Tracker:Settings() end end)
  F.button("Reset the tracker", function() local c = trk(); c.scale, c.at = 1, nil; LM:Replace() end)
  F.done()
  return w
end
BUILD.popups = function()
  local w, F = optWindow("popups", "Pop-ups", 300)
  local p = Q.db.popups
  F.note("Quest item and objective pop-ups show here, one under the other.", 2)
  F.check("Show pop-ups", function() return p.on end, function(v) p.on = v end)
  F.check("Sound", function() return p.sound end, function(v) p.sound = v end)
  F.button("Reset the spot", function() p.at = nil; LM:Replace() end)
  F.done()
  return w
end
BUILD.bosses = function()
  local w, F = optWindow("bosses", "Boss tracker", 300)
  F.note("Opens by itself inside a dungeon.", 1)
  F.button("Reset the spot", function() Q.db.bossWin = Q.db.bossWin or {}; Q.db.bossWin.at = nil; LM:Replace() end)
  F.done()
  return w
end
function LM:RefreshOptions()
  for _, w in pairs(optWin) do if w:IsShown() then for _, u in ipairs(w.updaters) do pcall(u) end end end
end
function LM:CloseOptions() for _, w in pairs(optWin) do w:Hide() end; optOpen = nil end
function LM:OptionsOpen() return optOpen end
-- open (or close, when it is open already) the settings of one thing, under its box (above it when no room)
function LM:Options(key)
  if not BUILD[key] then return end
  if optOpen == key then LM:CloseOptions(); LM:Select(nil) return end
  LM:CloseOptions()
  local w = optWin[key]
  if not w then w = BUILD[key](); optWin[key] = w end
  for _, u in ipairs(w.updaters) do pcall(u) end
  local anchor = movers[key]
  w:ClearAllPoints()
  local s = anchor and (anchor:GetEffectiveScale() / UIParent:GetEffectiveScale()) or 1
  local bottom, cx = anchor and anchor:GetBottom(), anchor and anchor:GetCenter()
  if bottom and cx then
    bottom = bottom * s
    if bottom - 46 > (w:GetHeight() or 200) then w:SetPoint("TOP", UIParent, "BOTTOMLEFT", cx * s, bottom - 30)
    else w:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", cx * s, (anchor:GetTop() or 0) * s + 22) end
  else
    w:SetPoint("CENTER")
  end
  optOpen = key
  w:Show()
  LM:Select(key)
end
-- the box whose settings are open gets a gold edge
function LM:Select(key)
  for k, m in pairs(movers) do
    local on = k == key and optOpen == key
    local c = on and T.c.gold or EDGE
    for _, t in ipairs(m.edges) do t:SetColorTexture(c[1], c[2], c[3], 0.95) end
  end
end

-- ------------------------------------------------------------------ the panel
local function buildPanel()
  panel = T.Window("QuesticusLayoutPanel", 380, 196, "Edit layout and look", nil)
  panel:SetFrameStrata("DIALOG")
  panel:ClearAllPoints()
  panel:SetPoint("TOP", 0, -90)
  local hint = T.Text(panel, 11)
  hint:SetPoint("TOPLEFT", 14, -34)
  hint:SetWidth(352)
  hint:SetJustifyH("LEFT")
  hint:SetText(L["Click a box for its settings. Drag it to move it, drag the grip in its corner to resize it."])
  panel.upd = {}
  local function chk(text, get, set, x, y)
    local b = T.Check(panel, text, get, function(v) set(v); drawGrid() end)
    b:SetPoint("TOPLEFT", x, y)
    b:SetWidth(160)
    panel.upd[#panel.upd + 1] = function() b:Refresh() end
  end
  chk("Show grid", function() return look().grid ~= false end, function(v) look().grid = v end, 14, -70)
  chk("Snap to grid", function() return look().snap end, function(v) look().snap = v end, 190, -70)
  local gl = T.Text(panel, 11)
  gl:SetPoint("TOPLEFT", 14, -104)
  gl:SetText(L["Grid size"])
  local s = T.Slider(panel, 8, 64, 4, function() return look().gridSize or 32 end,
    function(v) look().gridSize = v; drawGrid() end, function(v) return ("%d px"):format(v) end, 200)
  s:SetPoint("TOPLEFT", 110, -102)
  panel.upd[#panel.upd + 1] = s.Refresh
  local reset = T.Button(panel, "Reset positions and sizes", 190, 24)
  reset:SetPoint("BOTTOMLEFT", 14, 14)
  reset:SetScript("OnClick", function() LM:Reset() end)
  local done = T.Button(panel, "Done", 140, 24)
  done:SetPoint("BOTTOMRIGHT", -14, 14)
  done:SetScript("OnClick", function() LM:Leave() end)
  if UISpecialFrames then table.insert(UISpecialFrames, "QuesticusLayoutPanel") end
  panel:Hide()
  -- (closed with Escape or its x: that is leaving too)
  panel:SetScript("OnHide", function() if active and not LM.leaving then LM:Leave() end end)
end

-- ------------------------------------------------------------------ in and out
-- going in: the panel and the boxes fade in while the real things come under their boxes
local function fadeIn()
  local t = 0
  panel:SetScript("OnUpdate", function(s, el)
    t = t + math.min(el, 0.05)
    local k = math.min(1, t / 0.3)
    s:SetAlpha(k)
    for _, m in pairs(movers) do m:SetAlpha(k) end
    if k >= 1 then s:SetScript("OnUpdate", nil) end
  end)
end
function LM:Active() return active end
function LM:Enter()
  if active then return end
  -- Ellesmere mode: EllesmereUI's own Unlock Mode (Questicus' things are in it, with everything else)
  if Q.Ellesmere and Q.Ellesmere.OpenUnlock and Q.Ellesmere.OpenUnlock() then return end
  if InCombatLockdown and InCombatLockdown() then Q:Print(L["Not in combat - try the layout again after the fight."]) return end
  active = true
  LM.leaving = nil
  if _G.QuesticusOptions then _G.QuesticusOptions:Hide() end
  if not panel then buildPanel() end
  for _, u in ipairs(panel.upd) do u() end
  panel:SetAlpha(0)
  panel:Show()
  -- the real guide, arrow and tracker under their boxes (the arrow with an example on it)
  LM.wasShown = {}
  if Q.ShowGuide and not (Q.CollectOnly and Q.CollectOnly()) then
    local f = _G.QuesticusGuide
    LM.wasShown.guide = f and f:IsShown() or false
    LM.guideShown = Q.db.guide.shown
    pcall(Q.ShowGuide, Q)
  end
  if Q.Arrow and Q.Arrow.Preview then pcall(Q.Arrow.Preview, Q.Arrow, true) end
  for _, e in ipairs(ELEMS) do
    local m = movers[e.key] or makeMover(e)
    m:SetAlpha(0)
    m:Show()
    placeMover(m)
  end
  drawGrid()
  LM.previewing = true
  for _, e in ipairs(ELEMS) do attach(e) end
  fadeIn()
end
-- (a setting changed: the boxes keep their place and the real things ride on them)
function LM:Refresh()
  if not active then return end
  local sh = UIParent:GetHeight() or 900
  for _, e in ipairs(ELEMS) do
    local m = movers[e.key]
    if m then
      local sc = scaleOf(e)
      if math.abs((m:GetScale() or 1) - sc) > 0.001 and spot(e) then
        -- a new size (a Size slider): the top left corner stays where it is
        local left, top = corner(m)
        setSpot(e, { "TOPLEFT", left / sc, (top - sh) / sc })
      end
      placeMover(m)
      attach(e)
    end
  end
end
function LM:Replace()
  if not active then
    for _, e in ipairs(ELEMS) do plainApply(e) end
    return
  end
  for _, e in ipairs(ELEMS) do if movers[e.key] then placeMover(movers[e.key]); attach(e) end end
end
function LM:Leave()
  if not active or LM.leaving then return end
  LM.leaving = true
  LM.previewing = nil
  LM:CloseOptions()
  LM:Select(nil)
  for _, m in pairs(movers) do m:Hide() end
  if grid then grid:Hide() end
  for _, e in ipairs(ELEMS) do plainApply(e) end
  if Q.Arrow and Q.Arrow.Preview then pcall(Q.Arrow.Preview, Q.Arrow, false) end
  -- the guide goes back to how it was (hidden, if you had it closed)
  if LM.wasShown and LM.wasShown.guide == false and _G.QuesticusGuide then
    _G.QuesticusGuide:Hide()
    Q.db.guide.shown = LM.guideShown
  end
  if Q.Tracker and Q.Tracker.Refresh then pcall(Q.Tracker.Refresh, Q.Tracker) end
  if panel then panel:SetScript("OnUpdate", nil); panel:Hide() end
  active, LM.leaving = false, nil
end
function LM:Reset()
  for _, e in ipairs(ELEMS) do
    setSpot(e, nil)
    setScale(e, 1)
  end
  for _, e in ipairs(ELEMS) do
    plainApply(e)
    if movers[e.key] then placeMover(movers[e.key]); attach(e) end
  end
  if Q.Arrow then Q.Arrow:Refresh() end
  LM:RefreshOptions()
end
Q:On("PLAYER_REGEN_DISABLED", function() if active then LM:Leave() end end)
Q:Command("layout", "move and resize the guide, arrow, tracker and pop-ups on a grid", function()
  if active then LM:Leave() else LM:Enter() end
end)
