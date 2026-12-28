-- Questicus' big window and the side bar (user 2026-12-22, on the drawings: "I like the character page, that could be used, I
-- like the sidebar idea, obviously we still need the tracker/ route planner, its the main part of the addon ... I like the
-- big window idea aswell"; "all sidebar should be options the user can choose, make the ellesmere theme the main theme";
-- "Build it all").
--  * The window (/qc open, the guide's Open button, every guide's command): the pages on the left, the step you're on at the
--    bottom of all of them. A page is drawn with Kit.lua: HB.Page({ key, title, icon, draw = fn(canvas, width, height) -> height }).
--  * The side bar: every page as an icon - beside the guide, in it under its title, or under the guide, on
--    the mouse (Q.db.hub.bar = "beside" / "inside" / "hover" / "off").
-- Q.db.hub.own = the guides open in windows of their own instead (the ones from before).
local Q = Questicus
local L = Q.L
local T = Q.T
local P = Q.Planner
local D = Q.Data
local HB = {}
Q.Hub = HB
local floor, max, min = math.floor, math.max, math.min
local ceil = math.ceil

HB.W, HB.H = 976, 612
HB.NAV = 142
HB.PAGES, HB.BY = {}, {}
HB.page = "today"
HB.state = {}                                  -- what a page remembers while you play (a tab, a chosen row)
local win, foot

function HB.Cfg()
  local h = type(Q.db.hub) == "table" and Q.db.hub or {}
  Q.db.hub = h
  return h
end
-- p.split = px: the page has a list of its own on the left, that scrolls by itself: draw(c, w, h, list canvas, its width, head
-- canvas, its width), with p.head px on top for the title and the tabs (both may be a function)
function HB.Title(p) return type(p.title) == "function" and p.title() or L[p.title] end
function HB.Page(p) HB.PAGES[#HB.PAGES + 1] = p; HB.BY[p.key] = p; p.i = #HB.PAGES end
-- (a page your level hides from the list is still there while a button or command has it open)
function HB.List()
  local out = {}
  for _, p in ipairs(HB.PAGES) do if not p.when or p.when() or (HB.Shown(p.key)) then out[#out + 1] = p end end
  table.sort(out, function(a, b) return (a.order or a.i) < (b.order or b.i) end)
  return out
end
-- the state of a page: a table of its own, { tab = ..., pick = ... }
function HB.St(key) local s = HB.state[key]; if not s then s = {}; HB.state[key] = s end return s end

-- ------------------------------------------------------------------ helpers for the pages
-- the arrow to the nearest way into a dungeon
function HB.LeadTo(area, name)
  local bp = Q.Planner.NearestPoint(D:Entrance(area))
  if bp and Q.GearGuide.WayTo(bp, name) then return true end
  Q:Print(L("%s: its entrance isn't known yet.", name or "?"))
  return false
end
-- "1,640 yd" to the step you're on; nil: no spot, "far": another continent
function HB.Distance()
  local p, st = Q.Guide:Target()
  if not p then return nil end
  if st and st.run then
    local y = Q.RunGuide.Yards(st)
    return y and y > 0 and L("about %d yd", y) or nil
  end
  local d = D.Dist(D:PlayerPos(), p)
  if d >= D.FAR then return L["another continent"] end
  return L("%d yd", floor(d))
end
function HB.Spec()
  local role = Q.Gear.SpecPicked() and L[Q.Gear.RoleName(Q.Gear:Role())]
  local ok, cls = pcall(UnitClass, "player")
  cls = ok and not Q.Secret(cls) and type(cls) == "string" and cls or ""
  local n = Q.player.name
  n = type(n) == "string" and not Q.Secret(n) and n or ""
  return n .. (n ~= "" and ", " or "") .. (role and (role .. " ") or "") .. cls
end

-- ------------------------------------------------------------------ the window
local function navRow(i)
  local b = CreateFrame("Button", nil, win.nav)
  b.sel = T.RFill(b, { 0, 0, 0, 0 }, 4, "BACKGROUND", 0, 1)
  b.mark = b:CreateTexture(nil, "BORDER")
  b.mark:SetPoint("TOPLEFT", 1, -6); b.mark:SetPoint("BOTTOMLEFT", 1, 6); b.mark:SetWidth(2)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetSize(22, 22); b.icon:SetPoint("LEFT", 9, 0)
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  T.RoundIcon(b.icon)
  b.text = T.Text(b, 13, T.c.text)
  b.text:SetPoint("LEFT", 39, 0); b.text:SetPoint("RIGHT", -3, 0)
  b.text:SetWordWrap(false)
  b.hl = T.Glow(b, 0.06, 4, 1)
  b:SetScript("OnClick", function(s) HB.Show(s.key) end)
  win.rows[i] = b
  return b
end
local function drawNav()
  local list = HB.List()
  local h = min(35, floor((HB.H - 28 - 38 - 60) / max(1, #list)))
  local a, f = T.c.accent, T.c.bg2
  for i, p in ipairs(list) do
    local b = win.rows[i] or navRow(i)
    b.key = p.key
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", 0, -8 - (i - 1) * h); b:SetPoint("RIGHT", win.nav, "RIGHT", 0, 0); b:SetHeight(h)
    local on = p.key == HB.page
    b.sel:SetVertexColor(f[1] + a[1] * 0.12, f[2] + a[2] * 0.1, f[3] + a[3] * 0.08, on and 1 or 0)
    b.mark:SetColorTexture(a[1], a[2], a[3], on and 1 or 0)
    T.Pic(b.icon, p.icon)
    b.icon:SetAlpha(on and 1 or 0.8)
    b.text:SetText(HB.Title(p))
    local c = on and T.c.text or T.c.dim
    b.text:SetTextColor(c[1], c[2], c[3])
    b:Show()
  end
  for i = #list + 1, #win.rows do win.rows[i]:Hide() end
  -- the endgame percentage under the pages
  local pr = D:Ready() and (Q.player.level or 1) >= 60 and Q.Complete and Q.Complete.Part() or nil
  win.pct:SetShown(pr ~= nil); win.pctBar:SetShown(pr ~= nil); win.pctName:SetShown(pr ~= nil); win.all:SetShown(pr ~= nil)
  if pr then win.pct:SetText(floor(pr * 100) .. "%"); win.pctBar:SetValue(pr) end
end
-- the step you're on, at the bottom of every page
local function drawFoot()
  -- (the step the arrow follows, like the guide's own)
  local s = P.steps and (P.steps[Q.Guide.focus] or P.steps[1])
  local idle = Q.Today and Q.Today.On()
  local paused = P.Paused()
  foot.skip:SetShown(not paused and Q.Guide.CanSkip(s))
  foot.skip:SetText(Q.Guide.SkipLabel(s))
  if s then foot.skip.tip = Q.Guide.SkipTip(s) end
  foot.pause:SetText(paused and "Go on" or "Pause")
  foot.pause:SetShown(paused or s ~= nil)
  local x = HB.W - 12
  local nl = HB.ListCount and HB.ListCount() or 0
  foot.list:SetShown(nl > 0)
  if nl > 0 then foot.list:SetText(L("List (%d)", nl)) end
  for _, b in ipairs({ foot.route, foot.list, foot.pause, foot.skip }) do
    if b:IsShown() then
      local w = max(56, floor((b.label:GetStringWidth() or 40) + 20))
      b:SetWidth(w); b:ClearAllPoints(); b:SetPoint("RIGHT", foot, "LEFT", x, 0)
      x = x - w - 6
    end
  end
  local text
  if paused then text = L["Route paused."]
  elseif s then text = Q.Guide.StepText(s, true)
  elseif idle then text = L["Nothing is routed until you pick something."]
  else text = L["No quests to route right now."] end
  foot.now:SetText(s and not paused and L["Now"] or "")
  local nw = s and not paused and (foot.now:GetStringWidth() or 24) + 10 or 0
  T.Pic(foot.icon, s and Q.Guide.StepIcon(s) or (Q.MEDIA .. "i_questicus"), nil, true)
  foot.text:ClearAllPoints()
  foot.text:SetPoint("LEFT", 36 + nw, 0)
  foot.text:SetText(text)
  -- (something you just did: said here for a few seconds)
  local note = HB.note and (GetTime and GetTime() or 0) < HB.noteTo and HB.note or nil
  foot.glow:SetShown(note ~= nil)
  if note then
    foot.now:SetText(""); nw = 0
    T.Pic(foot.icon, "Interface\\RaidFrame\\ReadyCheck-Ready", nil, true)
    foot.text:ClearAllPoints(); foot.text:SetPoint("LEFT", 36, 0)
    foot.text:SetText(Q.Color(T.HEX.good, note))
  end
  local d = s and not paused and not note and HB.Distance() or nil
  foot.dist:SetText(d or "")
  local dw = d and (foot.dist:GetStringWidth() or 60) or 0
  local tw = foot.text.GetUnboundedStringWidth and foot.text:GetUnboundedStringWidth() or foot.text:GetStringWidth() or 200
  local room = x - (36 + nw) - dw - 24
  foot.text:SetWidth(max(40, min(room, tw + 2)))
end
-- a line at the bottom of the window for what a click just did
function HB.Say(text, sec)
  if not HB.Shown() then return false end
  HB.note, HB.noteTo = text, (GetTime and GetTime() or 0) + (sec or 5)
  drawFoot()
  return true
end
local function button(parent, text, fn)
  local b = T.Button(parent, text, 60, 22)
  b:SetScript("OnClick", function() GameTooltip:Hide(); fn() end)
  return b
end
local function build()
  local cfg = HB.Cfg()
  win = T.Window("QuesticusHub", HB.W, HB.H, "Questicus", cfg)
  -- (a new frame is there at once: this one opens in HB.Show)
  win:Hide()
  -- (the same layer as the world map, step details and the guides' own windows: what you open last is in front)
  win:SetFrameStrata("MEDIUM")
  if win.SetToplevel then win:SetToplevel(true) end
  Q.T.Scale(win, cfg.scale or 1)
  if UISpecialFrames then table.insert(UISpecialFrames, "QuesticusHub") end
  win.rows = {}
  win.who = T.Text(win.bar, 12, T.c.dim)
  win.who:SetPoint("RIGHT", win.close, "LEFT", -8, 0)
  win.nav = CreateFrame("Frame", nil, win)
  win.nav:SetPoint("TOPLEFT", 2, -26); win.nav:SetPoint("BOTTOMLEFT", 2, 38)
  win.nav:SetWidth(HB.NAV)
  local bg = win.nav:CreateTexture(nil, "BACKGROUND", nil, -7)
  bg:SetAllPoints(); bg:SetColorTexture(0, 0, 0, 0.22)
  local ln = win.nav:CreateTexture(nil, "BORDER")
  ln:SetTexture("Interface\\Buttons\\WHITE8x8"); ln:SetVertexColor(T.c.line[1], T.c.line[2], T.c.line[3], 1); T.Skin(ln, T.c.line)
  ln:SetPoint("TOPRIGHT"); ln:SetPoint("BOTTOMRIGHT"); ln:SetWidth(1)
  win.pctName = T.Text(win.nav, 12, T.c.dim); win.pctName:SetPoint("BOTTOMLEFT", 10, 20); win.pctName:SetWidth(HB.NAV - 60)
  win.pctName:SetJustifyH("LEFT"); win.pctName:SetWordWrap(false); win.pctName:SetText(L["Endgame"])
  win.pct = T.Text(win.nav, 12, T.c.text); win.pct:SetPoint("BOTTOMRIGHT", -10, 20)
  win.pctBar = T.Bar(win.nav, HB.NAV - 20, 5); win.pctBar:SetPoint("BOTTOMLEFT", 10, 10)
  -- (everything there is to do: a click shows what, Complete.lua)
  win.all = CreateFrame("Button", nil, win.nav)
  win.all:SetPoint("BOTTOMLEFT", 0, 0); win.all:SetPoint("BOTTOMRIGHT", 0, 0); win.all:SetHeight(42)
  T.Glow(win.all, 0.07, 4, 1)
  win.all:SetScript("OnClick", function() GameTooltip:Hide(); HB.Show("all") end)
  win.all:SetScript("OnEnter", function(s)
    GameTooltip:SetOwner(s, "ANCHOR_TOP")
    GameTooltip:AddLine(L["Everything there is to do"], 1, 1, 1)
    GameTooltip:AddLine(L["Quests, reputations, Legacy, dungeons and raids, exploration, professions, secrets and collections on this character. Click: what's left."], 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  win.all:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- the page
  win.host = CreateFrame("Frame", nil, win)
  win.host:SetPoint("TOPLEFT", HB.NAV + 18, -40); win.host:SetPoint("BOTTOMRIGHT", -18, 46)
  win.pageW, win.pageH = HB.W - HB.NAV - 36, HB.H - 40 - 46
  win.canvas = T.Kit.New(win.host, win.pageW)
  win.canvas.scroll:SetAllPoints()
  win.canvas.ox, win.canvas.oy = 0, 0
  win.side, win.top = false, false
  -- the bottom bar
  foot = CreateFrame("Frame", nil, win)
  foot:SetPoint("BOTTOMLEFT", 2, 2); foot:SetPoint("BOTTOMRIGHT", -2, 2); foot:SetHeight(36)
  T.RFill(foot, { 0, 0, 0, 0.3 }, 6, "BACKGROUND", 0)
  local fl = foot:CreateTexture(nil, "BORDER")
  fl:SetTexture("Interface\\Buttons\\WHITE8x8"); fl:SetVertexColor(T.c.line[1], T.c.line[2], T.c.line[3], 1); T.Skin(fl, T.c.line)
  fl:SetPoint("TOPLEFT"); fl:SetPoint("TOPRIGHT"); fl:SetHeight(1)
  foot.glow = T.RFill(foot, { 0.12, 0.45, 0.18, 0.55 }, 6, "BACKGROUND", 2); foot.glow:Hide()
  foot.icon = foot:CreateTexture(nil, "ARTWORK"); foot.icon:SetSize(18, 18); foot.icon:SetPoint("LEFT", 10, 0)
  foot.now = T.Text(foot, 12, T.c.dim); foot.now:SetPoint("LEFT", 36, 0)
  foot.text = T.Text(foot, 12, T.c.text); foot.text:SetWordWrap(false)
  foot.dist = T.Text(foot, 12, T.c.accent); foot.dist:SetPoint("LEFT", foot.text, "RIGHT", 10, 0)
  foot.skip = button(foot, "Skip", function() if P.steps and P.steps[1] then Q.Guide.SkipStep() end HB.Soon() end)
  foot.skip.tip = L["Skip this quest - it won't be routed again (/qc unskip brings skipped quests back)."]
  foot.pause = button(foot, "Pause", function() P.SetPaused(not P.Paused()); HB.Refresh() end)
  foot.list = button(foot, "List", function() HB.FlipList() end)
  foot.list.tip = "EyeKneed's shopping list"
  foot.route = button(foot, L["Show route"], function() HB.Show("route") end)
  local acc = 0
  win:SetScript("OnUpdate", function(_, el)
    acc = acc + el
    if acc < 0.5 then return end
    acc = 0
    Q.Slide.Guard(win)
    if not Q.OnTaxi() then drawFoot() end
  end)
  win:SetScript("OnHide", function(self)
    GameTooltip:Hide()
    if self:IsShown() then return end          -- (the whole interface was hidden, Alt-Z or a film: it comes back as it was)
    local p = HB.BY[HB.page]
    if p and p.leave then p.leave() end
    HB.Rail()
    Q.Slide.Closed(self, HB.page)
  end)
end
HB.Frame = function() return win end
HB.Canvas = function() return win and win.canvas end
HB.Side = function() return win and win.side end
HB.Right = function() return HB.right3 end
-- scrolls so far that y is in sight (a step in the middle of a long chain)
function HB.ScrollTo(y) local c = win and win.canvas; if c then c:ScrollTo(max(0, y)) end end
function HB.Shown(key) return win ~= nil and win:IsShown() and (key == nil or HB.page == key) end

-- draw what's shown again; a page that breaks says so instead of leaving half of it
function HB.Refresh()
  if not HB.Shown() then return end
  local p = HB.BY[HB.page]
  if not p then HB.page = "today"; p = HB.BY.today end
  win.title:SetText(Q.Color(T.HEX.accent, "Questicus"))
  win.who:SetText(HB.Spec())
  drawNav()
  drawFoot()
  local c = win.canvas
  HB.loading = nil
  c:Begin()
  for _, x in pairs(HB.extras or {}) do x:Hide() end
  -- a list on the left with its own scrolling, or one board for all of it
  local function val(v) if type(v) == "function" then return v() end return v end
  local split = not p.embed and p.split and D:Ready() and val(p.split) or nil
  local side, top, headH = win.side, win.top, val(p.head) or 60
  -- (and a third one on the right, for a page that wants it: also with a scroll of its own)
  local rw = split and p.right and p.right() or nil
  if rw and not HB.right3 then HB.right3 = T.Kit.New(win.host, rw) end
  local right = HB.right3
  if split and not side then
    side = T.Kit.New(win.host, 268); win.side = side
    top = T.Kit.New(win.host, win.pageW); win.top = top
  end
  if side then side:Begin(); top:Begin(); side.scroll:SetShown(split ~= nil); top.scroll:SetShown(split ~= nil) end
  if right then right:Begin(); right.scroll:SetShown(rw ~= nil) end
  c.scroll:ClearAllPoints()
  if split then
    local mw = win.pageW - split - 14 - (rw and rw + 14 or 0)
    top.scroll:ClearAllPoints(); top.scroll:SetPoint("TOPLEFT"); top.scroll:SetPoint("TOPRIGHT"); top.scroll:SetHeight(headH)
    side.scroll:ClearAllPoints(); side.scroll:SetPoint("TOPLEFT", 0, -headH); side.scroll:SetPoint("BOTTOMLEFT"); side.scroll:SetWidth(split)
    c.scroll:SetPoint("TOPLEFT", split + 14, -headH); c.scroll:SetPoint("BOTTOMRIGHT", rw and -(rw + 14) or 0, 0)
    if rw then
      right.scroll:ClearAllPoints(); right.scroll:SetPoint("TOPRIGHT", 0, -headH); right.scroll:SetPoint("BOTTOMRIGHT"); right.scroll:SetWidth(rw)
      right.w, right.ox, right.oy = rw, win.pageW - rw, headH
      right.body:SetWidth(rw)
      if right.page ~= p.key then right.page = p.key; right.scroll:SetVerticalScroll(0) end
    end
    side.w, c.w = split, mw
    side.body:SetWidth(split); c.body:SetWidth(mw)
    side.ox, side.oy, c.ox, c.oy, top.ox, top.oy = 0, headH, split + 14, headH, 0, 0
    if side.page ~= p.key then side.page = p.key; side.scroll:SetVerticalScroll(0) end
  else
    c.scroll:SetAllPoints()
    c.w, c.ox, c.oy = win.pageW, 0, 0
    c.body:SetWidth(win.pageW)
  end
  if p.embed then
    c:Finish(1); c.scroll:Hide()
    p.embed(win.host)
  else
    c.scroll:Show()
    local function none(cv)
      local _, th = cv:Text(0, 4, win.pageW, D.old and L["This ForeverDB has no quest details yet. Update it on CurseForge."] or L["Questicus needs the ForeverDB addon for its quest data."], 14, "accent", { wrap = true })
      return th + 10
    end
    local ok, h, h2, h3
    if split then ok, h, h2, h3 = pcall(p.draw, c, c.w, win.pageH - headH, side, split, top, win.pageW, rw and right or nil, rw)
    else ok, h = pcall(D:Ready() and p.draw or none, c, win.pageW, win.pageH) end
    if not ok then
      if geterrorhandler then geterrorhandler()(h) end
      c:Begin()
      if split then side:Begin(); top:Begin() end
      if right then right:Begin() end
      c:Text(0, 4, c.w, L["This page couldn't be drawn. Please report it with /bug."], 13, "bad", { wrap = true })
      h = 40
    end
    if Q.GearGuide then Q.GearGuide.Hold(false) end
    c:Finish(h or 1)
    if split then side:Finish(h2 or 1); top:Finish(1) elseif side then side:Finish(1); top:Finish(1) end
    if right then right:Finish(rw and h3 or 1) end
  end
end
-- (a frame a page needs that isn't on the board - the character's model: made once, hidden with every paint)
function HB.Extra(key, make)
  HB.extras = HB.extras or {}
  local f = HB.extras[key]
  if not f then f = make(win.canvas); HB.extras[key] = f end
  f:Show()
  return f
end
function HB.Soon(sec) if HB.Shown() then Q.Throttle("hub", sec or 0.15, HB.Refresh) end end

function HB.Show(key, arg)
  if not win then build() end
  local was = HB.page
  if key and HB.BY[key] then HB.page = key end
  local old, p = HB.BY[was], HB.BY[HB.page]
  if was ~= HB.page and old and old.leave then old.leave() end
  if p and p.enter then p.enter(arg) end
  if was ~= HB.page or not win:IsShown() then win.canvas.scroll:SetVerticalScroll(0) end
  if not win:IsShown() and HB.extras and HB.extras.model then HB.extras.model.__up = nil end
  -- (beside the guide, or where you put it; out of the page's button: Slide.lua)
  local fresh = not win:IsShown()
  if fresh then Q.Slide.Place(win) end
  win:Show()
  if win.Raise then win:Raise() end
  HB.Refresh()
  HB.Rail()
  if fresh then Q.Slide.Opened(win, HB.page) end
  return true
end
function HB.Hide() if win then win:Hide() end end
-- a guide's own Show: true = the big window has taken it
function HB.Take(key, arg)
  if HB.Cfg().own or not HB.BY[key] then return false end
  return HB.Show(key, arg)
end
function HB.Flip(key, arg)
  if HB.Cfg().own or not HB.BY[key] then return false end
  if HB.Shown(key) and arg == nil then HB.Hide() else HB.Show(key, arg) end
  return true
end

-- (one tab of a page: closes the window only when it's that tab you're looking at)
function HB.FlipTab(key, tab)
  if HB.Shown(key) and HB.St(key).tab == tab then HB.Hide() else HB.Show(key, tab) end
end

-- ------------------------------------------------------------------ the side bar on the guide
local rail
function HB.Bar()
  local v = HB.Cfg().bar
  return (v == "inside" or v == "hover" or v == "off") and v or "beside"
end
-- which side of the guide it is on: yours to set (Options > Look), it never changes by itself (user 2026-12-23: "the side bar with the icons
-- keeps switching sides automatically when I'm just trying to put it on the edge of the screen"). Never chosen: where it is now
local SIDE_W = 40                                      -- (about its width with the gap to the guide)
function HB.RailSide()
  local v = HB.Cfg().side
  if v ~= "left" and v ~= "right" then
    local g = Q.Guide and Q.Guide.Frame and Q.Guide.Frame()
    local x = g and g:GetLeft()
    if type(x) ~= "number" or Q.Secret(x) then return "left" end
    v = x < SIDE_W + 2 and "right" or "left"
    HB.Cfg().side = v
  end
  return v
end
-- how much room it takes inside the guide, under the title bar
function HB.BarH() return HB.Bar() == "inside" and 32 or 0 end
local function railButton(i)
  local b = CreateFrame("Button", nil, rail)
  b.edge = b:CreateTexture(nil, "BACKGROUND")
  b.edge:SetPoint("TOPLEFT", -1, 1); b.edge:SetPoint("BOTTOMRIGHT", 1, -1)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetAllPoints()
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  T.RoundIcon(b.icon, b.edge)
  b:SetScript("OnClick", function(s) GameTooltip:Hide(); HB.Flip2(s.key); Q.Ask.Icon() end)
  b:SetScript("OnEnter", function(s)
    s.icon:SetAlpha(1)
    if s.icon.SetDesaturation then s.icon:SetDesaturation(0) end
    if HB.Cfg().names == false then return end
    GameTooltip:SetOwner(s, HB.RailStands() and (HB.RailSide() == "left" and "ANCHOR_LEFT" or "ANCHOR_RIGHT") or "ANCHOR_BOTTOM")
    GameTooltip:AddLine(HB.Title(HB.BY[s.key]), 1, 1, 1)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function(s) GameTooltip:Hide(); s:Paint() end)
  function b:Paint()
    local on = HB.Shown(self.key)
    local a = T.c.accent
    self.edge:SetVertexColor(on and a[1] or 0, on and a[2] or 0, on and a[3] or 0, 1)
    self.icon:SetAlpha(on and 1 or 0.8)
    if self.icon.SetDesaturation then self.icon:SetDesaturation(on and 0 or 0.45) end
  end
  rail.b[i] = b
  return b
end
-- (the icons always open the big window's page, whatever the guides' own commands do)
function HB.Flip2(key) Q.Slide.NotePage(key); if HB.Shown(key) then HB.Hide() else HB.Show(key) end end
-- The icons over a room of long x whatever they need: as few lines as they fit in at 15 px or more, as big as fits (to 32), spread evenly
-- (user 2026-12-26: "Lock the size of the side bar in with the route planner so they always match in length"). -> size, how many in a line,
-- lines, the step along the line
local PAD = 5
local function spread(n, long)
  long = max(16, long - 2 * PAD)
  for lines = 1, n do
    local per = ceil(n / lines)
    local step = long / per
    if step >= 18 or per == 1 then return max(14, min(32, floor(step - 3))), per, lines, step end
  end
  return 14, 1, n, long
end
-- the bar stands at the guide's side. (The boss window as one line is too low for that: then it lies under it, as wide as that is)
function HB.RailStands() return HB.Bar() == "beside" and not (Q.RunWindow and Q.RunWindow.Small()) end
function HB.Rail()
  local g = Q.Guide and Q.Guide.Frame and Q.Guide.Frame()
  if not g then return end
  local mode, stands = HB.Bar(), HB.RailStands()
  -- (guide and bar stay on the screen together: the bar can stand right at its edge)
  if g.SetClampRectInsets then
    local s = stands and HB.RailSide() or nil
    local size, _, lines = spread(#HB.List(), g:GetHeight() or 334)
    local w = lines * (size + PAD) + PAD + 4
    g:SetClampRectInsets(s == "left" and -w or 0, s == "right" and w or 0, 0, 0)
  end
  -- (the boss window as one line has no room for it)
  if mode == "off" or mode == "inside" and Q.RunWindow and Q.RunWindow.Small() then if rail then rail:Hide() end Q.Slide.Follow() return end
  if not rail then
    rail = CreateFrame("Frame", "QuesticusSideBar", g)
    rail:EnableMouse(true)
    rail:SetClampedToScreen(true)
    if g.bar then g.bar:HookScript("OnDragStop", function() HB.Rail() end) end
    rail.b = {}
    rail.bg = T.RFill(rail, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.95 }, 6)
    T.Skin(rail.bg, T.c.bg)
    T.Border(rail, T.c.line, 6)
    HB.rail = rail
    -- (on the mouse: over the guide or the bar itself, and a moment longer)
    local acc, away = 0, 0
    local w = CreateFrame("Frame", nil, g)
    w:SetScript("OnUpdate", function(_, el)
      acc = acc + el
      if acc < 0.1 then return end
      if HB.Bar() == "hover" then
        if g:IsMouseOver() or (rail:IsShown() and rail:IsMouseOver()) then away = 0; if not rail:IsShown() then rail:Show() end
        else away = away + acc; if away > 0.6 and rail:IsShown() then rail:Hide() end end
      end
      acc = 0
    end)
  end
  local list = HB.List()
  local gw, gh = g:GetWidth() or 330, g:GetHeight() or 334
  -- (inside: one line of its own, in the middle; else as long as the guide)
  local along = mode ~= "inside" and (stands and gh or gw) or nil
  local s, per, lines, step
  if along then s, per, lines, step = spread(#list, along)
  else s = max(12, min(24, floor((gw - 16) / #list - 3))) end
  for i, p in ipairs(list) do
    local b = rail.b[i] or railButton(i)
    b.key = p.key
    b:SetSize(s, s)
    T.Pic(b.icon, p.icon, s)
    b:ClearAllPoints()
    if along then
      local line, at = floor((i - 1) / per), (i - 1) % per
      local a, c = floor(PAD + (at + 0.5) * step - s / 2 + 0.5), PAD + line * (s + PAD)
      if stands then b:SetPoint("TOPLEFT", c, -a) else b:SetPoint("TOPLEFT", a, -c) end
    else b:SetPoint("LEFT", (i - 1) * (s + 3), 0) end
    b:Paint()
    b:Show()
  end
  for i = #list + 1, #rail.b do rail.b[i]:Hide() end
  local wide = along and lines * (s + PAD) + PAD
  rail:ClearAllPoints()
  rail:SetFrameLevel((g:GetFrameLevel() or 1) + (mode == "inside" and Q.RunWindow and Q.RunWindow.shown and 40 or 5))
  if stands then
    rail:SetSize(wide, gh)
    if HB.RailSide() == "right" then rail:SetPoint("TOPLEFT", g, "TOPRIGHT", 4, 0)
    else rail:SetPoint("TOPRIGHT", g, "TOPLEFT", -4, 0) end
  -- (in the middle: what the round icon size leaves over is the same on both sides - user 2026-12-24 "center the buttons in the frame")
  elseif mode == "inside" then rail:SetSize(#list * (s + 3) - 3, 28); rail:SetPoint("TOP", g, "TOP", 0, -30)
  else
    rail:SetSize(gw, wide)
    -- (under the guide, above it where the screen ends)
    local b = g:GetBottom()
    if type(b) == "number" and not Q.Secret(b) and b < wide + 5 then rail:SetPoint("BOTTOM", g, "TOP", 0, 3)
    else rail:SetPoint("TOP", g, "BOTTOM", 0, -3) end
  end
  -- (in the guide: only the icons, the window itself is the panel)
  rail.bg:SetShown(mode ~= "inside")
  for _, e in ipairs(rail.__border or {}) do e:SetShown(mode ~= "inside") end
  if mode == "hover" then rail:SetShown(g:IsMouseOver() or rail:IsMouseOver()) else rail:Show() end
  -- (the window attached to the guide stands beside the bar)
  Q.Slide.Follow()
end

-- ------------------------------------------------------------------ when to look again
for _, e in ipairs({ "QC_PLAN_UPDATED", "QC_QUESTS_CHANGED", "QC_PREFS_CHANGED", "QC_LOOK", "QC_RUN_CHANGED", "QC_GMODE_CHANGED", "QC_DMODE_CHANGED",
  "QC_XMODE_CHANGED", "QC_EMODE_CHANGED", "QC_GRIND_LIST", "QC_SETTINGS" }) do Q:On(e, function() HB.Soon(0.15) end) end
-- (bags and reputation change all the time in a fight: after it)
local later
for _, e in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "UPDATE_FACTION", "CURRENCY_DISPLAY_UPDATE", "SKILL_LINES_CHANGED" }) do
  Q:On(e, function()
    if not HB.Shown() then return end
    if InCombatLockdown and InCombatLockdown() then later = true else HB.Soon(0.5) end
  end)
end
Q:On("PLAYER_REGEN_ENABLED", function() if later then later = nil; HB.Soon(0.5) end end)
-- (a key of its own: a click must not wait for it)
Q:On("GET_ITEM_INFO_RECEIVED", function() if HB.loading and HB.Shown() then Q.Throttle("hubload", 1, HB.Refresh) end end)
Q:On("QC_LOOK", function() HB.Rail() end)
Q:Command("open", "the big window: today, route, character, gear, dungeons, farming and everything else", function(arg)
  local k = type(arg) == "string" and arg:lower():match("%a+")
  if k and HB.BY[k] then HB.Show(k) else HB.Flip2(HB.page) end
end)
