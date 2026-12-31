-- Questicus along the bottom of the world map (user 2026-12-23: "Design a few different ways we can work questicus into the
-- map ... and maybe a button to access questicus from the map" - picked: "I like the bar in the map"): the step you're on, how
-- far it is, Skip, Pause, the list of steps (it opens upwards) and an icon for every page of the big window. The arrow at its
-- end folds it away to the Questicus button. The game's quest log beside the map stays as it is.
-- It keeps clear of the quest log's button and of other addons' things down there; Questicus Maps' coordinates move above it.
local Q = Questicus
local L = Q.L
local T, P, GD, HB, TK = Q.T, Q.Planner, Q.Guide, Q.Hub, Q.Tuck
local MB = {}
Q.MapBar = MB
local floor, max, min = math.floor, math.max, math.min

local H, ICON, GAP, ROW = 38, 22, 4, 22
local bar, list, sc

function MB.Cfg()
  if type(Q.db.mapBar) ~= "table" then Q.db.mapBar = {} end
  return Q.db.mapBar
end
function MB.On() return MB.Cfg().off ~= true end
function MB.Set(v) MB.Cfg().off = not v or nil; MB.Refresh() end
-- a dungeon's map lies over the world map (EverArrow's, or Questicus Maps' own): it has its controls down there
local function covered()
  for _, k in ipairs({ "EverArrowDungeonWorldMap", "QuesticusMapDungeonView" }) do
    local f = _G[k]
    if type(f) == "table" and f.IsVisible and f:IsVisible() then return true end
  end
  return false
end
local function wanted()
  return MB.On() and not covered() and Q.char ~= nil and Q.char.surveyDone and not (Q.CollectOnly and Q.CollectOnly()) and true or false
end

-- ------------------------------------------------------------------ its place
-- along the very bottom (user 2026-12-23: "the questicus map bar should be along the bottom"). Questicus Maps' coordinates stood there:
-- they go above the bar. Only what else is down there and can really be seen makes it shorter, or lifts it when hardly any width is left
local coords                         -- Questicus Maps' labels: { frame, its own point }
local function ours()
  if coords and coords.f:GetParent() == sc then return coords end
  coords = nil
  for _, f in ipairs({ sc:GetChildren() }) do
    if type(f) == "table" and type(rawget(f, "player")) == "table" and type(rawget(f, "cursor")) == "table" and rawget(f.cursor, "at") then coords = { f = f } end
  end
  return coords
end
local function isFull() local ok, v = pcall(function() return WorldMapFrame.IsMaximized and WorldMapFrame:IsMaximized() end); return ok and v == true end
-- (full screen, the game's border runs over the map's last pixels)
local function floorY() return isFull() and 22 or 4 end
-- the labels over the bar while it's there, else back where they were
local function liftCoords(up)
  local c = ours()
  if not c then return end
  local p, rel, rp, x, y = c.f:GetPoint(1)
  if type(x) ~= "number" or type(y) ~= "number" or p ~= "BOTTOMRIGHT" then return end
  if up then
    local want, wx = up, min(x, -46)                    -- (left of the tabs on the map's edge)
    if y == want and x == wx then return end
    -- (its own place, not the one it was lifted to before)
    if not c.y or x ~= c.mx or y ~= c.my then c.x, c.y = x, y end
    c.mx, c.my = wx, want
    c.f:ClearAllPoints(); c.f:SetPoint(p, rel, rp, wx, want)
  elseif c.y then
    c.f:ClearAllPoints(); c.f:SetPoint(p, rel, rp, c.x, c.y)
    c.x, c.y = nil, nil
  end
end
-- Questicus Maps' two tabs of a dungeon's map can stay behind when that closes, empty and over its own tabs: put away (its own map shows
-- them again when it opens)
local function tidy()
  local v = _G.QuesticusMapDungeonView
  if type(v) == "table" and v.IsVisible and v:IsVisible() then return end
  for _, f in ipairs({ WorldMapFrame:GetChildren() }) do
    local l = type(f) == "table" and rawget(f, "list")
    if type(l) == "table" and #l == 2 and type(l[1]) == "table" and rawget(l[1], "key") == "quests" and f:IsShown() then f:Hide() end
  end
end
MB.Tidy = tidy
-- can it be seen? (a button, or something drawn)
local function solid(f)
  if (f.GetEffectiveAlpha and f:GetEffectiveAlpha() or 1) < 0.1 then return false end
  if f.IsMouseEnabled and f:IsMouseEnabled() then return true end
  for _, r in ipairs({ f:GetRegions() }) do
    if r:IsShown() and (r:GetAlpha() or 1) > 0.05 then
      if r.GetText then local t = r:GetText(); if Q.Secret(t) or t and t ~= "" then return true end
      elseif r.GetTexture and (r:GetTexture() or r.GetAtlas and r:GetAtlas()) then return true end
    end
  end
  return false
end
-- what sits along the map's bottom, in the map's own units: { left, bottom, right, top }
local function inTheWay()
  local out, k = {}, sc:GetEffectiveScale() or 1
  local L0, B0 = sc:GetLeft(), sc:GetBottom()
  if type(L0) ~= "number" or type(B0) ~= "number" or Q.Secret(L0) then return out end
  local mine = ours()
  local function look(f, deep)
    if f == bar or f == list or f == sc.Child or mine and f == mine.f or type(f) ~= "table" or not f.GetLeft or f.IsForbidden and f:IsForbidden() then return end
    if not f:IsShown() then return end
    local l, b, w, h = f:GetLeft(), f:GetBottom(), f:GetWidth(), f:GetHeight()
    if type(l) == "number" and type(b) == "number" and type(w) == "number" and type(h) == "number" and not (Q.Secret(l) or Q.Secret(b) or Q.Secret(w) or Q.Secret(h)) and w > 4 and h > 4 and w <= 340 and h <= 340 then
      local s = (f:GetEffectiveScale() or 1) / k
      l, b = l * s - L0, b * s - B0
      if b < 110 and b > -20 and solid(f) then out[#out + 1] = { l, b, l + w * s, b + h * s } end
    elseif deep and f.GetChildren then
      for _, c in ipairs({ f:GetChildren() }) do look(c, false) end
    end
  end
  for _, c in ipairs({ sc:GetChildren() }) do look(c, true) end
  for _, c in ipairs({ WorldMapFrame:GetChildren() }) do if c ~= sc and c.GetChildren and c.arrow and c.main then for _, t in ipairs({ c:GetChildren() }) do look(t, false) end end end
  for _, c in ipairs(type(WorldMapFrame.overlayFrames) == "table" and WorldMapFrame.overlayFrames or {}) do look(c, false) end
  if type(WorldMapFrame.SidePanelToggle) == "table" then look(WorldMapFrame.SidePanelToggle, false) end
  return out
end
-- left, right and bottom of the bar on a map W wide with those things on it: at the bottom, unless less than three fifths of the
-- width is free there
function MB.Spot(W, obs, y0)
  y0 = y0 or 4
  local tries, best = { y0 }, nil
  for _, o in ipairs(obs) do if o[4] + 6 > y0 and o[4] + 6 <= y0 + 60 then tries[#tries + 1] = o[4] + 6 end end
  table.sort(tries)
  for _, y in ipairs(tries) do
    local l, r = 6, W - 6
    for _, o in ipairs(obs) do
      if o[2] < y + H and o[4] > y and o[3] > 0 and o[1] < W then
        if (o[1] + o[3]) / 2 < W / 2 then l = max(l, o[3] + 6) else r = min(r, o[1] - 6) end
      end
    end
    if not best or r - l > best[2] - best[1] + 1 then best = { l, r, y } end
    if r - l >= W * 0.6 then break end
  end
  return best[1], best[2], best[3]
end
local function place()
  local W, HH = sc:GetWidth(), sc:GetHeight()
  if type(W) ~= "number" or W < 200 then return end
  tidy()
  local l, r, y = MB.Spot(W, inTheWay(), floorY())
  -- (things that come and go: once it moved up for them it stays up, while the map keeps its size)
  if bar.forW == W and bar.forH == HH and bar.y and bar.y > y then l, r, y = bar.l, bar.r, bar.y end
  if r - l < 150 then l, r = 6, W - 6 end
  liftCoords(not MB.Cfg().fold and y + H + 5 or nil)
  if bar.forW == W and bar.forH == HH and bar.l == l and bar.r == r and bar.y == y then return end
  bar.forW, bar.forH, bar.l, bar.r, bar.y = W, HH, l, r, y
  bar:ClearAllPoints()
  bar:SetPoint("BOTTOMLEFT", sc, "BOTTOMLEFT", l, y)
  MB.Paint()
end
MB.Place = place

-- ------------------------------------------------------------------ the list of steps
local function rowsFit() return max(3, min(12, floor(((sc:GetHeight() or 400) - (bar.y or 8) - H - 40) / ROW))) end
local function paintList()
  local steps = P.steps or {}
  local open = MB.Cfg().list == true and not MB.Cfg().fold and #steps > 1
  list:SetShown(open)
  if not open then return end
  local n = min(rowsFit(), #steps)
  list.from = max(0, min(#steps - n, list.from or 0))
  local w = min(360, bar:GetWidth() or 360)
  for i = 1, n do
    local r = list.rows[i]
    if not r then
      r = CreateFrame("Button", nil, list)
      r:SetHeight(ROW)
      r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
      r.sel = T.RFill(r, { 1, 1, 1, 0.08 }, 4)
      r.hl = T.Glow(r, 0.07)
      r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(15, 15); r.icon:SetPoint("LEFT", 8, 0)
      r.no = T.Text(r, 11, T.c.dim); r.no:SetPoint("LEFT", 30, 0)
      r.text = T.Text(r, 12, T.c.text); r.text:SetPoint("LEFT", 52, 0); r.text:SetPoint("RIGHT", -8, 0); r.text:SetWordWrap(false)
      r:SetScript("OnClick", function(s, btn)
        GameTooltip:Hide()
        if btn == "RightButton" then GD:Menu(s.index, s) return end
        GD.focus = s.index
        Q.Arrow.Picked()
        GD:Refresh()
        GD.ShowOnMap(s.index)
      end)
      r:SetScript("OnEnter", function(s)
        local st = P.steps[s.index]
        if not st then return end
        GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
        GameTooltip:AddLine(GD.StepText(st), 1, 1, 1, true)
        for _, l in ipairs(GD.ObjectiveLines(st)) do GameTooltip:AddLine(l, 0.8, 0.8, 0.8, true) end
        GameTooltip:AddLine(L["Click: show it on the map and point the arrow there - right-click: more"], 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
      end)
      r:SetScript("OnLeave", function() GameTooltip:Hide() end)
      list.rows[i] = r
    end
    local at = list.from + i
    local s = steps[at]
    r.index = at
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", 2, -4 - (i - 1) * ROW); r:SetPoint("TOPRIGHT", -2, -4 - (i - 1) * ROW)
    T.Pic(r.icon, GD.StepIcon(s), 15, true); r.no:SetText(at .. "."); r.text:SetText(GD.StepText(s, true))
    r.sel:SetShown(at == (GD.focus or 1))
    r:Show()
  end
  for i = n + 1, #list.rows do list.rows[i]:Hide() end
  list:SetSize(w, n * ROW + 8)
  list.all, list.fit = #steps, n
  list.bar:Update()
end

-- ------------------------------------------------------------------ the bar
local function fit(b, least)
  local w = b.label:GetStringWidth()
  b:SetWidth(max(least, type(w) == "number" and not Q.Secret(w) and floor(w + 18) or least))
  return b:GetWidth()
end
local function wide(fs, most)
  local w = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()
  return min(most, type(w) == "number" and not Q.Secret(w) and floor(w + 2) or most)
end
function MB.Paint()
  if not (bar and bar:IsShown() and bar.l) then return end
  local fold = MB.Cfg().fold == true
  local steps = P.steps or {}
  local n = TK.Now(true)
  local W = fold and 58 or bar.r - bar.l
  bar:SetSize(W, H)
  bar.fold.t:Turn(fold and "right" or "left")
  local parts = { bar.icon, bar.text, bar.dist, bar.skip, bar.pause, bar.steps, bar.mode }
  if fold then
    for _, f in ipairs(parts) do f:Hide() end
    for _, b in ipairs(bar.pages) do b:Hide() end
    paintList()
    return
  end
  bar.icon:Show(); T.Pic(bar.icon, n.icon, 18, true)
  bar.text:Show(); bar.text:SetText(n.text)
  bar.dist:SetText(n.dist or "")
  local on = P.Paused()
  bar.skip:SetText(TK.SkipLabel(n.step))
  bar.pause:SetText(on and "Go on" or "Pause")
  bar.steps:SetText(L("%d steps", #steps))
  local dw = n.dist and wide(bar.dist, 150) or 0
  local show = { skip = TK.CanSkip(n.step), pause = on or not (Q.Today and Q.Today.On()), steps = #steps > 1, mode = true }
  local w = { skip = fit(bar.skip, 46), pause = fit(bar.pause, 54), steps = fit(bar.steps, 60) + 14 }
  local mname, now = Q.Modes.Label()
  local function modeText(s) bar.mode:SetText(s); w.mode = fit(bar.mode, 30) end
  modeText(mname)
  bar.mode.now = now ~= nil; bar.mode:Light()
  bar.steps:SetWidth(w.steps)
  -- (from the right: the fold arrow; from the left: the Questicus button and the step's icon)
  local room = W - 26 - 66 - (dw > 0 and dw + 10 or 0)
  for _, k in ipairs({ "skip", "pause", "steps", "mode" }) do if show[k] then room = room - w[k] - 6 end end
  if room < 100 then room = room + w.mode; modeText(Q.Modes.Short(mname)); room = room - w.mode end
  -- (a narrow map: the name of the step comes before Pause and the distance)
  if room < 100 and show.pause and not on then show.pause = false; room = room + w.pause + 6 end
  if room < 100 and dw > 0 then room = room + dw + 10; dw = 0 end
  local tw = wide(bar.text, max(40, room - 6))
  -- (the buttons of the pages before a long name of the mode or the step)
  local want = #HB.List() * (ICON + GAP) + 14
  if tw + want > room then room = room + w.mode; modeText(Q.Modes.Short(mname)); room = room - w.mode end
  if tw + want > room then tw = min(tw, max(170, room - want)) end
  bar.text:SetWidth(tw)
  local x = 66 + tw + 10
  bar.dist:SetShown(dw > 0)
  if dw > 0 then bar.dist:ClearAllPoints(); bar.dist:SetPoint("LEFT", x, 0); bar.dist:SetWidth(dw); x = x + dw + 10 end
  for _, k in ipairs({ "skip", "pause", "steps", "mode" }) do
    local b = bar[k]
    b:SetShown(show[k] and true or false)
    if show[k] then b:ClearAllPoints(); b:SetPoint("LEFT", x, 0); x = x + w[k] + 6 end
  end
  bar.steps.t:Turn(MB.Cfg().list and "down" or "up")
  -- the big window's pages: as many as there's room for
  local pages = HB.List()
  -- (a little smaller when they don't all fit)
  local size = max(16, min(ICON, floor((W - 26 - x - 4) / #pages) - GAP))
  local most = max(0, floor((W - 26 - x - 4) / (size + GAP)))
  for i, p in ipairs(pages) do
    local b = bar.pages[i]
    if not b then
      b = T.IconButton(bar, p.icon, ICON)
      b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      T.RoundIcon(b.icon)
      b:SetScript("OnClick", function(s) GameTooltip:Hide(); HB.Flip2(s.key) end)
      b:SetScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        GameTooltip:AddLine(HB.Title(HB.BY[s.key]), 1, 1, 1)
        GameTooltip:Show()
      end)
      bar.pages[i] = b
    end
    b.key = p.key
    b:SetSize(size, size)
    T.Pic(b.icon, p.icon, size)
    b:SetShown(i <= most)
    if i <= most then b:ClearAllPoints(); b:SetPoint("RIGHT", -26 - (min(most, #pages) - i) * (size + GAP), 0) end
  end
  for i = #pages + 1, #bar.pages do bar.pages[i]:Hide() end
  paintList()
end

local function build()
  sc = WorldMapFrame.ScrollContainer
  bar = CreateFrame("Frame", "QuesticusMapBar", sc)
  bar:SetSize(400, H)
  -- (above every pin on the map)
  bar:SetFrameLevel(min((sc:GetFrameLevel() or 1) + 9000, 9900))
  bar:EnableMouse(true)
  T.RFill(bar, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.95 }, 6)
  T.Border(bar, T.c.line, 6)
  bar.pages = {}
  bar.forW, bar.forH, bar.l, bar.r, bar.y = false, false, false, false, false
  local q = T.IconButton(bar, Q.MEDIA .. "icon", 26); q:SetPoint("LEFT", 7, 0)
  q:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  q:SetScript("OnClick", function(_, btn)
    GameTooltip:Hide()
    if btn == "RightButton" then TK.Toggle() else HB.Flip2(HB.page) end
  end)
  q:SetScript("OnEnter", function(s)
    GameTooltip:SetOwner(s, "ANCHOR_TOP")
    GameTooltip:AddLine("Questicus", T.c.accent[1], T.c.accent[2], T.c.accent[3])
    GameTooltip:AddLine(L["Click: the big window"], 1, 1, 1)
    GameTooltip:AddLine(L["Right-click: tuck the guide away / bring it back"], 1, 1, 1)
    GameTooltip:Show()
  end)
  bar.q = q
  bar.icon = bar:CreateTexture(nil, "ARTWORK"); bar.icon:SetSize(18, 18); bar.icon:SetPoint("LEFT", 42, 0)
  bar.text = T.Text(bar, 13, T.c.text); bar.text:SetPoint("LEFT", 66, 0); bar.text:SetWordWrap(false)
  bar.dist = T.Text(bar, 12, T.c.accent); bar.dist:SetWordWrap(false)
  bar.skip = T.Button(bar, "Skip", 46, 22)
  bar.skip:SetScript("OnClick", function() GD.SkipStep(); MB.Soon() end)
  bar.pause = T.Button(bar, "Pause", 54, 22)
  bar.pause:SetScript("OnClick", function() P.SetPaused(not P.Paused()); MB.Soon() end)
  bar.mode = T.Button(bar, "", 60, 22)
  bar.mode.now = false
  bar.mode.tip = "Click: swap modes"
  function bar.mode:Light() T.SetBorderColor(self, unpack(self.now and T.c.gold or T.c.accent)) end
  bar.mode:HookScript("OnLeave", function(s) s:Light() end)
  bar.mode:SetScript("OnClick", function(s) GameTooltip:Hide(); Q.Modes.Menu(s) end)
  bar.steps = T.Button(bar, "", 70, 22)
  bar.steps.label:ClearAllPoints(); bar.steps.label:SetPoint("LEFT", 9, 0)
  bar.steps.t = TK.Chevron(bar.steps, "up", 9); bar.steps.t:SetPoint("RIGHT", -7, 0)
  bar.steps:SetScript("OnClick", function() MB.Cfg().list = not MB.Cfg().list or nil; list.from = 0; MB.Paint() end)
  bar.fold = CreateFrame("Button", nil, bar); bar.fold:SetSize(20, 26); bar.fold:SetPoint("RIGHT", -3, 0)
  bar.fold.t = TK.Chevron(bar.fold, "left", 10); bar.fold.t:SetPoint("CENTER")
  bar.fold:SetScript("OnClick", function() GameTooltip:Hide(); MB.Cfg().fold = not MB.Cfg().fold or nil; MB.Paint() end)
  bar.fold:SetScript("OnEnter", function(s)
    GameTooltip:SetOwner(s, "ANCHOR_TOP")
    GameTooltip:AddLine(MB.Cfg().fold and L["Open the bar"] or L["Fold the bar away"], 1, 1, 1)
    GameTooltip:Show()
  end)
  bar.fold:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- the steps, over the bar's left end
  list = CreateFrame("Frame", "QuesticusMapSteps", bar)
  list:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 4)
  list:EnableMouse(true)
  T.RFill(list, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.95 }, 6)
  T.Border(list, T.c.line, 6)
  list.rows, list.from = {}, 0
  local function wheel(d) list.from = (list.from or 0) - d * 2; paintList() end
  list:EnableMouseWheel(true)
  list:SetScript("OnMouseWheel", function(_, d) wheel(d) end)
  list.bar = T.ScrollBar(list, { area = list, x = -5, top = 4, bottom = 4, step = 1, wheel = wheel,
    get = function() return list.from or 0, (list.all or 0) - (list.fit or 0), list.fit or 0 end, set = function(v) list.from = v; paintList() end })
  MB.bar, MB.list = bar, list
  -- (the bar hidden for a dungeon's map can't look for itself when that closes)
  local eye, wait = CreateFrame("Frame", nil, sc), 0
  MB.eye = eye
  eye:SetScript("OnUpdate", function(_, el)
    wait = wait + el
    if wait < 0.2 then return end
    wait = 0
    tidy()
    if wanted() ~= bar:IsShown() then MB.Refresh()
    -- (Questicus Maps puts its labels back whenever the map changes)
    elseif bar:IsShown() and bar.y then liftCoords(not MB.Cfg().fold and bar.y + H + 5 or nil) end
  end)
  local acc, slow = 0, 0
  bar:SetScript("OnUpdate", function(_, el)
    acc, slow = acc + el, slow + el
    if slow >= 1 then slow = 0; place() end
    if acc < 0.5 then return end
    acc = 0
    if MB.Cfg().fold then return end
    -- (only the distance; its coming or going, or a much longer one, lays the bar out again)
    local d = TK.Now(true).dist
    local had = bar.dist:IsShown()
    if (d ~= nil) ~= had or d and #d ~= #(bar.dist:GetText() or "") then MB.Paint() else bar.dist:SetText(d or "") end
  end)
end

function MB.Refresh()
  if Q.off then return end
  if not (WorldMapFrame and WorldMapFrame.ScrollContainer) then return end
  if not WorldMapFrame:IsShown() then return end
  if not bar then build() end
  if not wanted() then bar:Hide(); liftCoords(nil) return end
  bar.forW, bar.y = false, false
  bar:Show()
  place()
end
function MB.Soon() if bar and bar:IsVisible() then Q.Throttle("mapbar", 0.15, function() if bar:IsVisible() then if wanted() then MB.Paint() else MB.Refresh() end end end) end end

if WorldMapFrame and WorldMapFrame.HookScript then
  -- (a moment later: the map has its size and its own buttons then)
  WorldMapFrame:HookScript("OnShow", function() Q.After(0.05, MB.Refresh) end)
  WorldMapFrame:HookScript("OnSizeChanged", function() if bar then Q.Throttle("mapbarsize", 0.1, MB.Refresh) end end)
end
Q:On("QC_READY", function() MB.Refresh() end)
for _, e in ipairs({ "QC_PLAN_UPDATED", "QC_QUESTS_CHANGED", "QC_TARGET_CHANGED", "QC_LOOK", "QC_SETTINGS", "QC_PREFS_CHANGED", "QC_RUN_CHANGED" }) do Q:On(e, MB.Soon) end
