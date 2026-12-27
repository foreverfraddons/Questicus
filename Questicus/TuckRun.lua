-- The dungeon window tucked away (user 2026-12-23: "when tucked away in dungeon mode show a smaller version of the tracker" ... "a+c as one
-- option that includes a button to rotate it hirozontal/vertical and D the round one as an option"): a mini tracker - the time, the next
-- bosses' heads, how many are dead - lying or standing, or a round button with the next boss and a ring that fills up kill by kill. A
-- click brings the window back; the mouse over it shows the next bosses. Tuck.lua says when; the board is RunWindow.lua's.
local Q = Questicus
local L = Q.L
local T, TK, RW = Q.T, Q.Tuck, Q.RunWindow
local floor, max, min = math.floor, math.max, math.min

function TK.RunPicked() return TK.Cfg().run == "round" and "round" or "mini" end
function TK.RunStyle() return TK.RunPicked() == "round" and "runround" or "runmini" end
function TK.RunTurned() return TK.Cfg().runTurned == true end
function TK.InRun() return TK.On() and RW.On() end
function TK.SetRun(v) TK.Cfg().run = v == "round" and "round" or "mini"; TK.RunDirty() end
function TK.Turn(v) TK.Cfg().runTurned = v and true or nil; TK.RunDirty() end
-- something changed: drawn anew (the time alone goes on by itself)
local version = 0
function TK.RunDirty() version = version + 1; if TK.On() then TK.Paint() end end
for _, e in ipairs({ "QC_RUN_CHANGED", "QC_PLAN_UPDATED", "QC_QUESTS_CHANGED", "QC_LOOK", "QC_SETTINGS", "QC_PREFS_CHANGED" }) do
  Q:On(e, function() version = version + 1; TK.Soon() end)
end
function TK.RunItems(out)
  local s = TK.RunPicked()
  out[#out + 1] = { L["Mini tracker"], L["Your dungeon window, smaller: the time, the next bosses and how many are dead."], function() TK.SetRun("mini") end, sel = s == "mini" }
  if s == "mini" then out[#out + 1] = { TK.RunTurned() and L["Turn it: horizontal"] or L["Turn it: vertical"], nil, function() TK.Turn(not TK.RunTurned()) end } end
  out[#out + 1] = { L["Round button"], L["The next boss, with a ring that fills up kill by kill."], function() TK.SetRun("round") end, sel = s == "round" }
end

local function canvas(b, w)
  local c = T.Kit.New(b, w)
  c.scroll:SetAllPoints(b)
  c.nobar = true
  c.scroll:EnableMouseWheel(false)
  c.scroll:EnableMouse(false)
  c.body:EnableMouse(false)
  return c
end
local function draw(c, w, h, fn)
  c.w = w
  c.body:SetWidth(w)
  c:Begin()
  local ok, err = pcall(fn, c)
  if not ok and geterrorhandler then geterrorhandler()(err) end
  c:Finish(h)
end
local function num(v) return type(v) == "number" and not Q.Secret(v) and v or nil end

-- ------------------------------------------------------------------ 1. the mini tracker
-- one place for both ways it lies: the side it is nearer to, how far from it (0 = stuck to it), how far from the top. Turned, it keeps
-- that corner.
local STICK, PAST = 24, 5
local function units(b)
  local w, h = TK.Screen()
  local k = (UIParent:GetEffectiveScale() or 1) / (b:GetEffectiveScale() or 1)
  return w * k, h * k
end
function TK.RunSpot()
  local a = TK.Cfg().runAt
  if type(a) == "table" and type(a.x) == "number" and type(a.y) == "number" then return a.side == "right" and "right" or "left", max(0, a.x), max(0, a.y) end
  local l, t, r, w = TK.GuideAt()
  if not l then return "left", 0, 200 end
  local right = (l + r) / 2 > w / 2
  return right and "right" or "left", max(0, right and w - r or l), max(0, -t)
end
local HW, HH, VW = 290, 46, 52
local function mini()
  local b = CreateFrame("Button", "QuesticusTuckRun", UIParent)
  b:SetFrameStrata(TK.LAYER)
  b:SetSize(HW, HH)
  b:SetMovable(true)
  b.run = true
  b.fill = T.RFill(b, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 1 }, 6)
  T.Border(b, T.c.line, 6)
  b.c = canvas(b, HW)
  b.arrow = TK.Chevron(b.c.ink, "down", 10)
  b.turn = CreateFrame("Button", nil, b)
  b.turn:SetSize(18, 18)
  b.turn.icon = b.turn:CreateTexture(nil, "OVERLAY"); b.turn.icon:SetSize(13, 13); b.turn.icon:SetPoint("CENTER"); b.turn.icon:SetTexture(Q.MEDIA .. "i_turn")
  local function tint(k) b.turn.icon:SetVertexColor(k[1], k[2], k[3], 1) end
  tint(T.c.gold)
  b.turn:SetScript("OnClick", function() GameTooltip:Hide(); TK.NoPeek(); TK.Turn(not TK.RunTurned()) end)
  b.turn:SetScript("OnEnter", function(s)
    tint(T.c.accent)
    GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
    GameTooltip:AddLine(TK.RunTurned() and L["Turn it: horizontal"] or L["Turn it: vertical"], 1, 1, 1)
    GameTooltip:Show()
  end)
  b.turn:SetScript("OnLeave", function() tint(T.c.gold); GameTooltip:Hide() end)
  TK.Wire(b)
  b.seen, b.time = -1, false
  function b:Place()
    local side, x, y = TK.RunSpot()
    local w, h = units(self)
    local sw, sh = self:GetWidth() or HW, self:GetHeight() or HH
    x, y = min(x, max(0, w - sw)), min(y, max(0, h - sh))
    -- (standing at the side: its rounded corners are past the edge)
    if x == 0 and TK.RunTurned() then x = -PAST end
    self:ClearAllPoints()
    if side == "right" then self:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -x, -y) else self:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, -y) end
    self.side = side
  end
  function b:Start() self.moving = true; self:StartMoving() end
  function b:Stop()
    if not self.moving then return end
    self.moving = false
    self:StopMovingOrSizing()
    local l, r, t = num(self:GetLeft()), num(self:GetRight()), num(self:GetTop())
    local w, h = units(self)
    if l and r and t then
      local right = (l + r) / 2 > w / 2
      local x = max(0, right and w - r or l)
      TK.Cfg().runAt = { side = right and "right" or "left", x = x < STICK and 0 or floor(x + 0.5), y = floor(max(0, h - t) + 0.5) }
    end
    self.seen = -1
    self:Paint()
  end
  function b:Paint()
    if self.time then self.time:SetText(RW.Time()) end
    if self.seen == version or self.moving then return end
    local board = RW.Board()
    if not board then return end
    self.seen = version
    self.fill:SetVertexColor(T.c.bg[1], T.c.bg[2], T.c.bg[3], RW.Alpha())
    local list, more = RW.Heads(board)
    local count = L("%d of %d", board.dead, board.all)
    -- (which half it is isn't known yet: the question instead of the bosses; the mouse over it shows the answers)
    if board.ask then list, more, count = {}, 0, TK.RunTurned() and "?" or L["Which half?"] end
    local side, x0 = TK.RunSpot()
    self.arrow:ClearAllPoints(); self.turn:ClearAllPoints()
    if TK.RunTurned() then
      local s = 27
      local h = 28 + #list * (s + 7) + (more > 0 and 18 or 0) + 20 + 40
      -- (what is past the edge doesn't count for the middle)
      local x = x0 == 0 and (side == "right" and -2 or 2) or 0
      self:SetSize(VW, h)
      draw(self.c, VW, h, function(c)
        self.time = c:Text(x, 9, VW, RW.Time(), 12, "accent", { center = true })
        local y = 28
        for _, e in ipairs(list) do RW.Head(c, x + (VW - s) / 2, y, s, e); y = y + s + 7 end
        if more > 0 then c:Text(x, y, VW, "+" .. more, 12, "dim", { center = true }); y = y + 18 end
        c:Text(x, y, VW, count, 11, "text", { center = true })
      end)
      self.arrow:SetPoint("BOTTOM", self, "BOTTOM", x, 8); self.arrow:Turn(side == "right" and "left" or "right")
      self.turn:SetPoint("BOTTOM", self, "BOTTOM", x, 21)
    else
      self:SetSize(HW, HH)
      draw(self.c, HW, HH, function(c)
        c:Icon(10, 10, 13, Q.MEDIA .. "clock", nil, { color = "accent" })
        self.time = c:Text(28, 10, 56, RW.Time(), 12, "text")
        local s, x = 22, HW - 47
        if more > 0 then c:Text(x, 10, 26, "+" .. more, 12, "dim", { right = true }); x = x - 28 end
        for i = #list, 1, -1 do x = x - s; RW.Head(c, x, 6, s, list[i]); x = x - 5 end
        c:Text(x - 3, 10, max(20, x - 88), count, 12, "dim", { right = true })
        if not board.ask then RW.Strip(c, 10, 34, HW - 20, board.list) end
      end)
      self.turn:SetPoint("TOPRIGHT", -23, -7)
      self.arrow:SetPoint("TOPRIGHT", self, "TOPRIGHT", -9, -11); self.arrow:Turn("down")
    end
    self.turn:SetFrameLevel((self:GetFrameLevel() or 1) + 30)
    self:Place()
  end
  b:HookScript("OnHide", function(s) if s.moving then s:Stop() end end)
  return b
end

-- ------------------------------------------------------------------ 2. the round button
local SIZE, R = 70, 31
local function round()
  local b = CreateFrame("Button", "QuesticusTuckRunRound", UIParent)
  b:SetFrameStrata(TK.LAYER)
  b:SetSize(SIZE, SIZE)
  b:SetMovable(true)
  b:SetClampedToScreen(true)
  -- (the lines under it stay on the screen as well)
  if b.SetClampRectInsets then b:SetClampRectInsets(0, 0, 0, -34) end
  b.run = true
  local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetTexture(Q.MEDIA .. "disc")
  b.bg, b.dots = bg, {}
  b.c = canvas(b, SIZE)
  b.count = T.Text(b, 12, T.c.text, "OUTLINE"); b.count:SetPoint("TOP", b, "BOTTOM", 0, -2); b.count:SetWordWrap(false)
  b.time = T.Text(b, 12, T.c.accent, "OUTLINE"); b.time:SetPoint("TOP", b.count, "BOTTOM", 0, -2); b.time:SetWordWrap(false)
  TK.Wire(b)
  b.seen, b.side = -1, false
  function b:Place()
    local at = TK.Cfg().runRound or TK.Cfg().round
    self:ClearAllPoints()
    if type(at) == "table" and at[1] then self:SetPoint(at[1], UIParent, at[1], at[2], at[3]) return end
    local l, t = TK.GuideAt()
    if l then self:SetPoint("TOPLEFT", UIParent, "TOPLEFT", l, t) else self:SetPoint("LEFT", 20, 100) end
  end
  function b:Start() self.moving = true; self:StartMoving() end
  function b:Stop()
    if not self.moving then return end
    self.moving = false
    self:StopMovingOrSizing()
    TK.Cfg().runRound = T.PlaceOf(self) or TK.Cfg().runRound
    self:Place()
  end
  -- a piece of the ring for each boss, small discs close together
  function b:Ring(list)
    local n, used = #list, 0
    local per = max(2, floor(84 / max(1, n)))
    local step = 2 * math.pi / n
    -- (a gap of about two discs between the pieces; one boss: all the way round)
    local gap = n > 1 and min(step * 0.4, 0.16) or 0
    for i, e in ipairs(list) do
      local k = (e.state == "dead" or e.state == "next") and (e.state == "dead" and T.c.accent or T.c.gold) or e.state == "missing" and RW.RED or T.c.line
      for j = 0, per - 1 do
        used = used + 1
        local d = self.dots[used]
        if not d then d = self:CreateTexture(nil, "ARTWORK"); d:SetTexture(Q.MEDIA .. "disc"); d:SetSize(5, 5); self.dots[used] = d end
        local a = (i - 1) * step + gap / 2 + (step - gap) * (n > 1 and j / (per - 1) or j / per)
        d:ClearAllPoints(); d:SetPoint("CENTER", math.sin(a) * R, math.cos(a) * R)
        d:SetVertexColor(k[1], k[2], k[3], 1); d:Show()
      end
    end
    for i = used + 1, #self.dots do self.dots[i]:Hide() end
  end
  function b:Paint()
    self.time:SetText(RW.Time())
    if self.seen == version or self.moving then return end
    local board = RW.Board()
    if not board then return end
    self.seen = version
    self.bg:SetVertexColor(T.c.bg[1], T.c.bg[2], T.c.bg[3], max(0.6, RW.Alpha()))
    self.count:SetText(board.ask and "?" or L("%d of %d", board.dead, board.all))
    self:Ring(board.ask and {} or board.list)
    draw(self.c, SIZE, SIZE, function(c) if board.ask then c:Text(0, 24, SIZE, "?", 20, "gold", { center = true }) return end; RW.Head(c, 12, 12, SIZE - 24, board.next or (RW.Heads(board, true))[1] or board.list[#board.list]) end)
  end
  b:HookScript("OnHide", function(s) if s.moving then s:Stop() end end)
  return b
end
TK.MAKE.runmini, TK.MAKE.runround = mini, round

-- ------------------------------------------------------------------ the quick look: the next bosses with what is better for you
local PW, MOST = 330, 6
local peek
function TK.RunPeek(a)
  local board = RW.Board()
  if not board then return end
  if not peek then
    peek = CreateFrame("Frame", "QuesticusTuckRunPeek", UIParent)
    TK.runPeek = peek
    peek:SetFrameStrata(TK.LAYER); peek:SetFrameLevel(60)
    peek:SetClampedToScreen(true)
    peek:EnableMouse(true)
    peek:SetSize(PW, 40)
    T.RFill(peek, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.95 }, 6)
    T.Border(peek, T.c.line, 6)
    peek.c = T.Kit.New(peek, PW)
    peek.c.scroll:SetAllPoints(peek); peek.c.nobar = true
    peek.away, peek.time, peek.look = 0, false, 0
    peek:SetScript("OnUpdate", function(s, el)
      if s.time then s.time:SetText(RW.Time()) end
      local x = s.anchor
      if s:IsMouseOver() or x and x:IsShown() and x:IsMouseOver() then s.away = 0 else s.away = s.away + el end
      if not (x and x:IsShown()) or s.away > 0.4 then s:Hide() return end
      -- (somebody left, the hearthstone is ready)
      s.look = s.look + el
      if s.look > 1 then s.look = 0; Q.RunOut.Check(TK.RunAgain) end
    end)
  end
  peek.anchor, peek.away = a, 0
  -- (nothing in here is for you: all that still live)
  local rows, more, any = {}, 0, false
  for _, e in ipairs(board.list) do if e.state == "next" or e.state == "todo" or e.state == "skipped" then any = true end end
  for _, e in ipairs(board.list) do
    if e.state ~= "dead" and (e.state ~= "off" or not any) then if #rows < MOST then rows[#rows + 1] = e else more = more + 1 end end
  end
  -- (time, money and XP on top, as in the window: the mouse over the money says where it comes from - user 2026-12-24 "for all modes")
  local h = 38 + max(1, #rows) * 34 + (more > 0 and 20 or 0)
  if board.ask then h = 33 + 8 + 24 + 2 * 49 + 5 end
  local out = not board.ask and Q.RunOut.Over(board)
  if out then h = h + Q.RunOut.Height() end
  peek:SetSize(PW, h)
  Q.RunOut.shown = false
  draw(peek.c, PW, h, function(c)
    peek.time = RW.ClockLine(c, 12, 10, false, true)
    c:Rect(10, 30, PW - 20, 1, "line", 1)
    local y = 33
    if board.ask then RW.AskPanel(c, y + 8, PW) return end
    if #rows == 0 then c:Text(12, y + 9, PW - 24, L["Run done"], 13, "accent") end
    for _, e in ipairs(rows) do
      c:Card(4, y, PW - 8, 33, { flat = e.state ~= "next", sel = e.state == "next", fn = function() RW.Pick(e.b.name) end })
      RW.Head(c, 11, y + 3, 26, e)
      local _, all = RW.Loot(e, 4)
      local st, sc = RW.StateText(e)
      if #all.ups > 0 and e.state ~= "missing" then st, sc = #all.ups == 1 and L["1 upgrade"] or L("%d upgrades", #all.ups), "good" end
      c:Text(PW - 14, y + 10, 120, st, 12, sc, { right = true })
      c:Text(46, y + 9, PW - 46 - (st == "" and 14 or 134), e.name, 13, e.state == "next" and "gold" or "text")
      y = y + 34
    end
    if more > 0 then c:Text(12, y + 2, PW - 24, more == 1 and L["and 1 more boss"] or L("and %d more bosses", more), 12, "dim"); y = y + 20 end
    if out then Q.RunOut.Draw(c, #rows == 0 and y + 34 or y, PW) end
  end)
  Q.T.Scale(peek, a:GetScale() or 1)
  peek:ClearAllPoints()
  local lying = a:GetName() == "QuesticusTuckRun" and not TK.RunTurned()
  local _, sh = units(a)
  if lying then
    local b = num(a:GetBottom())
    local right = a.side == "right"
    if b and b < h + 10 and b < sh / 2 then peek:SetPoint(right and "BOTTOMRIGHT" or "BOTTOMLEFT", a, right and "TOPRIGHT" or "TOPLEFT", 0, 3)
    else peek:SetPoint(right and "TOPRIGHT" or "TOPLEFT", a, right and "BOTTOMRIGHT" or "BOTTOMLEFT", 0, -3) end
  else
    local l, w = num(a:GetLeft()), (units(a))
    if l and l > w / 2 then peek:SetPoint("TOPRIGHT", a, "TOPLEFT", -4, 0) else peek:SetPoint("TOPLEFT", a, "TOPRIGHT", 4, 0) end
  end
  peek:Show()
end
function TK.RunAgain() if peek and peek:IsShown() and peek.anchor and peek.anchor:IsShown() then TK.RunPeek(peek.anchor) end end
-- (money or loot while it's open: painted again)
Q:On("QC_RUN_CHANGED", function()
  if peek and peek:IsShown() and peek.anchor then Q.Throttle("runpeek", 0.3, function() if peek:IsShown() and peek.anchor:IsShown() then TK.RunPeek(peek.anchor) end end) end
end)
