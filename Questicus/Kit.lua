-- Questicus' drawing board for the big window's pages (Hub.lua, HubPages*.lua): a page is painted from top to bottom every
-- time something changes, with cards, texts, icons, bars and buttons taken from a pool. Nothing is kept between two
-- paints, so a page can't show something old, and a new look (Options > Look) needs nothing but another paint.
-- Three layers on one scrolling body: cards under texts and icons, buttons on top.
local Q = Questicus
local T = Q.T
local WHITE = "Interface\\Buttons\\WHITE8x8"
local floor, max, min = math.floor, math.max, math.min
local K = {}
K.__index = K
T.Kit = K

-- the colour of a name ("gold", "dim" ...) or { r, g, b, a }
local function col(c) if type(c) == "string" then return T.c[c] or T.c.text end return c or T.c.text end
K.QUAL = { [0] = { 0.62, 0.62, 0.62 }, { 1, 1, 1 }, { 0.12, 1, 0 }, { 0.3, 0.64, 1 }, { 0.73, 0.36, 1 }, { 1, 0.5, 0 } }
function K.Qual(q) return K.QUAL[q or 1] or K.QUAL[1] end

local function tipOn(self)
  local o = self.o
  if not o or not (o.tip or o.item) then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  if o.item then
    local function set() GameTooltip:SetHyperlink(o.link or "item:" .. o.item) end
    -- (a card with words of its own says where it's from)
    if o.tip then Q.GearWhy.Quiet(set) else set() end
  end
  local t = type(o.tip) == "function" and o.tip() or o.tip
  if type(t) == "string" then t = { t } end
  if o.item and t and t[1] then GameTooltip:AddLine(" ") end
  -- (a line that isn't there is false, never nil: the ones after it would be lost)
  for i, l in ipairs(t or {}) do
    if not l then -- nothing
    elseif i == 1 and not o.item then GameTooltip:AddLine(l, 1, 1, 1, true) else GameTooltip:AddLine(l, 0.8, 0.8, 0.8, true) end
  end
  GameTooltip:Show()
end
local function click(self, btn)
  local o = self.o
  if not o then return end
  if o.item and IsShiftKeyDown and IsShiftKeyDown() then
    local link = select(2, Q.GetItemInfo(o.link or o.item))
    if link then if ChatEdit_InsertLink then ChatEdit_InsertLink(link) elseif ChatFrameUtil and ChatFrameUtil.InsertLink then ChatFrameUtil.InsertLink(link) end end
    return
  end
  GameTooltip:Hide()
  if btn == "RightButton" then if o.right then o.right(self) end
  elseif o.fn then o.fn(self) end
end

function K.New(parent, w)
  local c = setmetatable({ n = {}, pool = {}, w = w }, K)
  c.scroll = CreateFrame("ScrollFrame", nil, parent)
  c.body = CreateFrame("Frame", nil, c.scroll)
  c.body:SetSize(w, 1)
  c.scroll:SetScrollChild(c.body)
  local lv = (c.body:GetFrameLevel() or 1)
  c.ink = CreateFrame("Frame", nil, c.body)
  c.ink:SetAllPoints()
  c.ink:SetFrameLevel(lv + 8)
  c.ink:EnableMouse(false)
  c.lv = lv
  c.scroll:EnableMouseWheel(true)
  c.scroll:SetScript("OnMouseWheel", function(_, d) c:ScrollTo((c.scroll:GetVerticalScroll() or 0) - d * 60) end)
  return c
end
function K:ScrollTo(v)
  local h = self.scroll:GetHeight() or 0
  local room = max(0, (self.body:GetHeight() or 0) - h)
  v = max(0, min(room, v))
  self.scroll:SetVerticalScroll(v)
  -- (nobar: a board as high as what is on it)
  if self.nobar then return end
  if not self.bar then
    if room < 1 then return end
    self.bar = T.ScrollBar(self.scroll, { area = self.scroll, x = 6, level = 20, set = function(p) self:ScrollTo(p) end,
      wheel = function(d) self:ScrollTo((self.scroll:GetVerticalScroll() or 0) - d * 60) end,
      get = function()
        local view = self.scroll:GetHeight() or 0
        return self.scroll:GetVerticalScroll() or 0, max(0, (self.body:GetHeight() or 0) - view), view
      end })
  end
  self.bar:Update()
end
-- the bar of a list on the board: len long, from x (its middle), y down - flat: from x, y (its middle) to the right. all lines, of which
-- fit are seen, from top on; set(line) = scrolled there
function K:Slide(x, y, len, all, fit, top, set, flat)
  if all <= fit then return end
  local b = self:Take(flat and "hbar" or "vbar", function(c) return T.ScrollBar(c.body, { flat = flat, least = 1 }) end)
  local o = b.o
  o.step, o.set = 1, set
  o.wheel = function(d) set(max(0, min(all - fit, top - d))) end
  o.get = function() return top, all - fit, fit end
  b:SetFrameLevel(self.lv + 18)
  if flat then b:SetSize(len, T.BAR); b:SetPoint("TOPLEFT", self.body, "TOPLEFT", x, -(y - T.BAR / 2))
  else b:SetSize(T.BAR, len); b:SetPoint("TOPLEFT", self.body, "TOPLEFT", x - T.BAR / 2, -y) end
  b:Update()
  return b
end

-- ------------------------------------------------------------------ a paint
function K:Begin()
  -- (a window brought to the front moves everything in it to other levels)
  self.lv = self.body:GetFrameLevel() or self.lv
  self.ink:SetFrameLevel(self.lv + 8)
  for k in pairs(self.pool) do self.n[k] = 0 end
end
function K:Finish(h)
  for k, l in pairs(self.pool) do for i = (self.n[k] or 0) + 1, #l do l[i]:Hide() end end
  self.body:SetHeight(max(1, h))
  self.h = h
  self:ScrollTo(self.scroll:GetVerticalScroll() or 0)
end
function K:Take(kind, make)
  local l = self.pool[kind]
  if not l then l = {}; self.pool[kind] = l end
  local n = (self.n[kind] or 0) + 1
  self.n[kind] = n
  local o = l[n]
  if not o then o = make(self); l[n] = o end
  o:ClearAllPoints()
  o:Show()
  return o
end

-- a text; o = { right = align right (x = its right edge), center, wrap, lines, pad }; returns the FontString and its height
function K:Text(x, y, w, text, size, color, o)
  size = size or 12
  local fs = self:Take("text", function(c) return T.Text(c.ink, 12) end)
  if fs.__f ~= T.FONT or fs.__s ~= size then fs:SetFont(T.FONT, size, ""); fs.__f, fs.__s = T.FONT, size end
  local k = col(color)
  fs:SetTextColor(k[1], k[2], k[3], k[4] and k[4] > 0.9 and 1 or 1)
  fs:SetAlpha(o and o.alpha or 1)
  fs:SetJustifyH(o and o.right and "RIGHT" or o and o.center and "CENTER" or "LEFT")
  fs:SetJustifyV("TOP")
  fs:SetWordWrap(o and o.wrap and true or false)
  if fs.SetMaxLines then fs:SetMaxLines(o and o.lines or 0) end
  fs:SetSpacing(o and o.wrap and 3 or 0)
  fs:SetHeight(0)
  if o and o.right then fs:SetPoint("TOPRIGHT", self.body, "TOPLEFT", x, -y) else fs:SetPoint("TOPLEFT", self.body, "TOPLEFT", x, -y) end
  fs:SetWidth(w and w > 0 and w or 0)
  fs:SetText(text or "")
  return fs, fs:GetStringHeight() or size
end
-- a texture on the ink layer; o = { coord = {l, r, t, b}, color, alpha, grey, h = height, sub }
function K:Icon(x, y, s, tex, border, o)
  if border then
    local b = self:Take("edge", function(c) return c.ink:CreateTexture(nil, "BACKGROUND") end)
    local k = border == true and { 0, 0, 0, 1 } or col(border)
    b:SetTexture(T.BoxTexture())
    b:SetVertexColor(k[1], k[2], k[3], o and o.alpha or 1)
    b:SetPoint("TOPLEFT", self.body, "TOPLEFT", x - 1, -y + 1)
    b:SetSize(s + 2, (o and o.h or s) + 2)
  end
  -- (sub: which one lies on top where pictures overlap - the pieces of a map, its pins)
  local sub = o and o.sub or 0
  local t = self:Take("icon" .. sub, function(c) return c.ink:CreateTexture(nil, "ARTWORK", nil, sub) end)
  T.RoundIcon(t, nil, not border)
  T.Pic(t, tex or "Interface\\Icons\\INV_Misc_QuestionMark", o and o.h or s)
  local c = o and o.coord
  if c then T.IconCoord(t, c[1], c[2], c[3], c[4])
  elseif border then T.IconCoord(t, 0.08, 0.92, 0.08, 0.92)
  else T.IconCoord(t, 0, 1, 0, 1) end
  local k = o and o.color and col(o.color)
  t:SetVertexColor(k and k[1] or 1, k and k[2] or 1, k and k[3] or 1, 1)
  t:SetAlpha(o and o.alpha or 1)
  if t.SetDesaturated then t:SetDesaturated(o and o.grey and true or false) end
  t:SetPoint("TOPLEFT", self.body, "TOPLEFT", x, -y)
  t:SetSize(s, o and o.h or s)
  return t
end
-- a plain rectangle: a line, a bar's part. under: beneath the cards
function K:Rect(x, y, w, h, color, alpha, under)
  local t = under and self:Take("under", function(c) local r = c.body:CreateTexture(nil, "ARTWORK"); r:SetTexture(WHITE); return r end)
    or self:Take("rect", function(c) local r = c.ink:CreateTexture(nil, "BORDER"); r:SetTexture(WHITE); return r end)
  local k = col(color)
  t:SetVertexColor(k[1], k[2], k[3], alpha or 1)
  t:SetPoint("TOPLEFT", self.body, "TOPLEFT", x, -y)
  -- (thin lines: whole pixels, or they are missing here and there)
  if h > 0 and h <= 2 then h = T.Px(h, self.body) end
  if w >= 0.5 and w <= 2 then w = T.Px(w, self.body) end
  t:SetSize(max(0.001, w), h)
  return t
end
-- a small surface with rounded corners, under the ink and over the cards; line: the colour of its border
function K:Round(x, y, w, h, color, alpha, line)
  local f = self:Take("round", function(c)
    local z = CreateFrame("Frame", nil, c.body)
    z:EnableMouse(false)
    z.bg = T.RFill(z, { 0, 0, 0, 0 }, 4)
    z.edge = T.Border(z, { 0, 0, 0, 0 }, 4)
    return z
  end)
  f:SetFrameLevel(self.lv + 7)
  f:SetPoint("TOPLEFT", self.body, "TOPLEFT", x, -y)
  f:SetSize(w, h)
  f:SetAlpha(1)
  local k = col(color)
  f.bg:SetVertexColor(k[1], k[2], k[3], alpha or 1)
  k = line and col(line)
  f.edge:SetShown(k and true or false)
  if k then f.edge:SetVertexColor(k[1], k[2], k[3], 1) end
  return f
end
function K:Bar(x, y, w, v, h, color)
  h = h or 5
  self:Round(x, y, w, h, { 0, 0, 0 }, 0.75)
  self:Rect(x + 1, y + 1, max(0.001, (w - 2) * max(0, min(1, v or 0))), h - 2, color or "accent")
end
function K:Tick(x, y, on, s)
  s = s or 13
  if on then return self:Icon(x, y, s, "Interface\\RaidFrame\\ReadyCheck-Ready") end
  return self:Round(x + 1, y + 1, s - 2, s - 2, "bg", 1, "dim")
end
-- a panel; o = { sel, fn, right, tip, item, flat = no fill, alpha, line = border colour, fill, under }
function K:Card(x, y, w, h, o)
  o = o or {}
  local b = self:Take("card", function(c)
    local f = CreateFrame("Button", nil, c.body)
    f:SetFrameLevel(c.lv + 3)
    f.bg = T.RFill(f, { 0, 0, 0, 0 })
    f.edge = T.Border(f, { 0, 0, 0, 0 })
    f.hl = T.Glow(f, 0.06, nil, 1)
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f:SetScript("OnClick", click)
    f:SetScript("OnEnter", function(s) tipOn(s); if s.o and s.o.over then s.o.over() end end)
    f:SetScript("OnLeave", function(s) GameTooltip:Hide(); if s.o and s.o.out then s.o.out() end end)
    return f
  end)
  b.o = o
  -- (under: a panel whose height is known only after what is on it was drawn - it lies beneath the other cards)
  b:SetFrameLevel(self.lv + (o.under and 1 or 3))
  b:SetPoint("TOPLEFT", self.body, "TOPLEFT", x, -y)
  b:SetSize(w, h)
  local a, f, l = T.c.accent, T.c.bg2, T.c.line
  -- (on: the one you picked, in a colour of its own)
  if o.on then b.bg:SetVertexColor(f[1] * 0.6 + a[1] * 0.36, f[2] * 0.6 + a[2] * 0.36, f[3] * 0.6 + a[3] * 0.36, 1)
  elseif o.sel then b.bg:SetVertexColor(f[1] + a[1] * 0.12, f[2] + a[2] * 0.1, f[3] + a[3] * 0.08, 1)
  elseif o.flat then b.bg:SetVertexColor(0, 0, 0, 0)
  else local k = o.fill and col(o.fill) or f; b.bg:SetVertexColor(k[1], k[2], k[3], o.alpha or 0.95) end
  if o.sel or o.on then b.edge:SetVertexColor(a[1], a[2], a[3], 1)
  elseif o.flat then b.edge:SetVertexColor(0, 0, 0, 0)
  else local k = o.line and col(o.line) or l; b.edge:SetVertexColor(k[1], k[2], k[3], o.line and 0.9 or T.EdgeAlpha(0.8)) end
  local on = o.fn ~= nil or o.right ~= nil or o.tip ~= nil or o.item ~= nil or o.over ~= nil
  b:EnableMouse(on)
  b.hl:SetShown(on)
  return b
end
-- the mouse wheel over a part of the board: fn(1 / -1); the mouse itself goes through to what lies under it. over: on top of another one
function K:Wheel(x, y, w, h, fn, over)
  local f = self:Take("wheel", function(c)
    local z = CreateFrame("Frame", nil, c.body)
    z:SetScript("OnMouseWheel", function(s, d) if s.fn then s.fn(d) end end)
    z:EnableMouse(false)
    z:EnableMouseWheel(true)
    return z
  end)
  f:SetFrameLevel(self.lv + (over and 16 or 14))
  f.fn = fn
  f:SetPoint("TOPLEFT", self.body, "TOPLEFT", x, -y)
  f:SetSize(w, h)
  return f
end
-- a button; w 0 = as wide as its text; o = { sel, tip, dim }; returns its width
function K:Button(x, y, w, h, text, fn, o)
  o = o or {}
  local b = self:Take("button", function(c)
    local f = CreateFrame("Button", nil, c.body)
    f:SetFrameLevel(c.lv + 12)
    f.bg = T.RFill(f, { 0, 0, 0, 1 })
    f.edge = T.Border(f, { 0, 0, 0, 1 })
    f.label = T.Text(f, 12)
    f.label:SetPoint("CENTER")
    f.label:SetWordWrap(false)
    f:SetScript("OnClick", click)
    f:SetScript("OnEnter", function(s)
      local a = T.c.accent
      s.edge:SetVertexColor(a[1], a[2], a[3], 1)
      tipOn(s)
    end)
    f:SetScript("OnLeave", function(s) s:Edge(); GameTooltip:Hide() end)
    function f:Edge() local k = self.o and self.o.sel and T.c.accent or T.c.line; self.edge:SetVertexColor(k[1], k[2], k[3], k == T.c.line and T.EdgeAlpha(1) or 1) end
    return f
  end)
  b:SetFrameLevel(self.lv + 12)
  b.o = { fn = fn, tip = o.tip, sel = o.sel }
  if b.__f ~= T.FONT then b.label:SetFont(T.FONT, 12, ""); b.__f = T.FONT end
  b.label:SetWidth(0)
  b.label:SetText(text)
  local tw = b.label:GetStringWidth() or 40
  if Q.Secret(tw) then tw = 60 end
  if not w or w == 0 then w = floor(tw + 22) elseif tw > w - 8 then b.label:SetWidth(w - 8) end
  b:SetSize(w, h or 22)
  if o.right then b:SetPoint("TOPRIGHT", self.body, "TOPLEFT", x, -y) else b:SetPoint("TOPLEFT", self.body, "TOPLEFT", x, -y) end
  local f, a = T.c.bg2, T.c.accent
  if o.sel then b.bg:SetVertexColor(f[1] + a[1] * 0.14, f[2] + a[2] * 0.12, f[3] + a[3] * 0.1, 1) else b.bg:SetVertexColor(f[1] * 0.85, f[2] * 0.85, f[3] * 0.85, 1) end
  b:Edge()
  local k = o.dim and T.c.dim or o.good and T.c.good or T.c.gold
  b.label:SetTextColor(k[1], k[2], k[3], 1)
  return w, b
end
-- buttons next to each other that end at x; list = { { text, fn, sel, tip }, ... }; returns where they start
function K:Tabs(x, y, list)
  for i = #list, 1, -1 do
    local t = list[i]
    x = x - self:Button(x, y, 0, 24, t[1], t[2], { sel = t[3], tip = t[4], right = true }) - 5
  end
  return x
end
-- a page's title and the line under it; returns the y under both
function K:Head(title, sub, w)
  self:Text(0, 2, w or self.w * 0.55, title, 18, "accent")
  if not sub or sub == "" then return 36 end
  local _, h = self:Text(0, 26, w or self.w, sub, 12, "dim", { wrap = true, lines = 2 })
  return 26 + h + 12
end
-- a switch: on / off
function K:Switch(x, y, on, fn)
  self:Card(x, y, 32, 16, { fn = fn, fill = on and { T.c.accent[1] * 0.75, T.c.accent[2] * 0.75, T.c.accent[3] * 0.75 } or "bg", line = "line" })
  self:Round(on and x + 18 or x + 3, y + 3, 11, 10, on and "text" or "dim", 1)
end
-- a field to type in: text as it stands, fn(text) when it's done (Enter, a click elsewhere), Escape: as it was; o = { hint, tip, max = letters }. While it's
-- being typed in, a paint leaves its text alone
function K:Input(x, y, w, h, text, fn, o)
  local b = self:Take("input", function(c)
    local f = CreateFrame("EditBox", nil, c.body)
    f.typing, f.was = false, ""
    f:SetAutoFocus(false)
    f:SetTextInsets(6, 6, 0, 0)
    f:SetMaxLetters(16)
    f.bg = T.RFill(f, { 0, 0, 0, 1 })
    f.edge = T.Border(f, { 0, 0, 0, 1 })
    f.hint = T.Text(f, 12)
    f.hint:SetPoint("LEFT", 6, 0)
    f:SetScript("OnEditFocusGained", function(s) s.typing = true; s.hint:Hide(); s:HighlightText(); pcall(s.RegisterEvent, s, "GLOBAL_MOUSE_DOWN") end)
    -- (a click elsewhere ends it: the game leaves the keyboard with the field otherwise)
    f:SetScript("OnEvent", function(s) if s.typing and not s:IsMouseOver() then s:ClearFocus() end end)
    local function finish(s)
      if not s.typing then return end
      s.typing = false
      pcall(s.UnregisterEvent, s, "GLOBAL_MOUSE_DOWN")
      s:HighlightText(0, 0)
      local t = s:GetText() or ""
      s.hint:SetShown(t == "")
      if t ~= s.was and s.o and s.o.fn then s.was = t; s.o.fn(t) end
    end
    f:SetScript("OnEditFocusLost", finish)
    f:SetScript("OnHide", function(s) if s.typing then s:ClearFocus(); finish(s) end end)
    -- (o.live: told with every letter)
    f:SetScript("OnTextChanged", function(s, user) if user and s.typing and s.o and s.o.live then s.was = s:GetText() or ""; s.o.live(s.was) end end)
    f:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
    f:SetScript("OnEscapePressed", function(s) s:SetText(s.was); s:ClearFocus() end)
    f:SetScript("OnEnter", tipOn)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return f
  end)
  o = o or {}
  b:SetFrameLevel(self.lv + 12)
  if b.__f ~= T.FONT then b:SetFont(T.FONT, 12, ""); b.hint:SetFont(T.FONT, 12, ""); b.__f = T.FONT end
  b.o = { fn = fn, tip = o.tip, live = o.live }
  b:SetMaxLetters(o.max or 16)
  local k, l, t, d = T.c.bg, T.c.line, T.c.text, T.c.dim
  b.bg:SetVertexColor(k[1] * 0.6, k[2] * 0.6, k[3] * 0.6, 1)
  b.edge:SetVertexColor(l[1], l[2], l[3], 1)
  b:SetTextColor(t[1], t[2], t[3])
  b.hint:SetTextColor(d[1], d[2], d[3])
  b.hint:SetText(o.hint or "")
  b:SetPoint("TOPLEFT", self.body, "TOPLEFT", x, -y)
  b:SetSize(w, h)
  if b.typing ~= true then b.was = text or ""; b:SetText(b.was); b.hint:SetShown(b.was == "") end
  return b
end
-- a slider from lo to hi in whole steps: get() / set(v). It stays the same frame from paint to paint, so it can be dragged while the page is drawn anew
function K:Range(x, y, w, lo, hi, get, set)
  local f = self:Take("range", function(c)
    local r
    r = T.Slider(c.body, 0, 1, 1, function() return r and r.o and r.o.get() or 0 end, function(v) if r and r.o then r.o.set(v) end end, function() return "" end, 100)
    return r
  end)
  -- (new ends move the button: not a choice of yours)
  f.o = false
  f:SetFrameLevel(self.lv + 12); f.slider:SetFrameLevel(self.lv + 13)
  f:SetPoint("TOPLEFT", self.body, "TOPLEFT", x, -y)
  f:SetSize(w, 20); f.slider:SetSize(w, 16)
  f.slider:SetMinMaxValues(lo, hi)
  f.o = { get = get, set = set }
  f.Refresh()
  return f
end
-- a creature in full, turning slowly. Until the game has sent its model there is only what lies under it. NOTHING but SetCreature before the
-- model is really there (Bosses.lua, BT.Still: touching an empty model took the game down, and a pcall doesn't help). So every creature has a
-- frame of its own: a late "loaded" can only mean this one, and it is turned only while the game says which file it shows
local function modelThere(m)
  if not m.GetModelFileID then return false end
  local ok, file = pcall(m.GetModelFileID, m)
  return ok and not Q.Secret(file) and type(file) == "number" and file > 0
end
function K:Model(x, y, w, h, nid)
  local f = self:Take("model" .. nid, function(c)
    local m = CreateFrame("PlayerModel", nil, c.body)
    m:EnableMouse(false)
    m.nid, m.there, m.turn = false, false, 0
    pcall(m.SetScript, m, "OnModelLoaded", function(s) Q.After(0, function() if s:IsVisible() and modelThere(s) then s.there = true end end) end)
    -- (hidden before its model came: asked for again)
    m:SetScript("OnShow", function(s)
      if not s.nid or s.there and modelThere(s) then return end
      s.there = false
      pcall(s.SetCreature, s, s.nid)
    end)
    m:SetScript("OnUpdate", function(s, el)
      if not s.there or not s.SetFacing then return end
      if not modelThere(s) then s.there = false return end
      s.turn = (s.turn + el * 0.5) % 6.2832
      s:SetFacing(s.turn)
    end)
    return m
  end)
  f:SetFrameLevel(self.lv + 9)
  f:SetPoint("TOPLEFT", self.body, "TOPLEFT", x, -y)
  f:SetSize(w, h)
  if not f.nid then f.nid = nid; if f:IsVisible() then pcall(f.SetCreature, f, nid) end end
  return f
end
-- a creature's face, round; b = { nid, icon, display, name }; o = { dead, ring = colour, back = colour behind it, mark = colour of a dot at its foot,
-- lock = that dot is a lock, fn, right, tip }
function K:Face(x, y, s, b, o)
  o = o or {}
  local f = self:Take("face", function(c)
    local f = CreateFrame("Button", nil, c.body)
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetPoint("TOPLEFT", 1, -1); f.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    f.model = CreateFrame("PlayerModel", nil, f)
    f.model:SetPoint("TOPLEFT", 1, -1); f.model:SetPoint("BOTTOMRIGHT", -1, 1)
    f.model:EnableMouse(false)
    f.round, f.mask = false, false
    if f.CreateMaskTexture then
      local ok, m = pcall(f.CreateMaskTexture, f)
      if ok and m and pcall(m.SetTexture, m, "Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE") then
        m:SetAllPoints(f.icon)
        if pcall(f.icon.AddMaskTexture, f.icon, m) then f.mask = m end
      end
    end
    -- (a model set while it wasn't drawn yet stays empty; one that loads a moment later is frozen then)
    f.model:SetScript("OnShow", function(m) if f.nid then Q.Bosses.Still(m, f.nid) end end)
    f.model.there = false
    -- (a moment after the game says so, never in the middle of loading it)
    pcall(f.model.SetScript, f.model, "OnModelLoaded", function(m)
      local nid = f.nid
      Q.After(0, function()
        if f.nid ~= nid or not m:IsVisible() then return end
        Q.Bosses.Loaded(m, nid)
        if not f.round then Q.Bosses.Portrait(f, nid) end
      end)
    end)
    -- (above the model: it would cover plain textures)
    f.top = CreateFrame("Frame", nil, f)
    f.top:SetAllPoints()
    f.top:EnableMouse(false)
    f.hole = f.top:CreateTexture(nil, "BACKGROUND")
    f.hole:SetAllPoints(); f.hole:SetTexture(Q.MEDIA .. "hole")
    f.ring = f.top:CreateTexture(nil, "BORDER")
    f.ring:SetPoint("TOPLEFT", -1, 1); f.ring:SetPoint("BOTTOMRIGHT", 1, -1); f.ring:SetTexture(Q.MEDIA .. "ring_face")
    -- (smooth: not pushed onto whole pixels, which left gaps in it)
    for _, t in ipairs({ f.ring, f.icon }) do
      if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end
    end
    f.dot = f.top:CreateTexture(nil, "ARTWORK")
    f.dot:SetTexture(Q.MEDIA .. "disc")
    f.lock = f.top:CreateTexture(nil, "OVERLAY")
    f:SetScript("OnClick", click)
    f:SetScript("OnEnter", tipOn)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return f
  end)
  f.o = o
  f:SetFrameLevel(self.lv + 9)
  f.model:SetFrameLevel(self.lv + 10)
  f.top:SetFrameLevel(self.lv + 12)
  f:SetPoint("TOPLEFT", self.body, "TOPLEFT", x, -y)
  f:SetSize(s, s)
  Q.Bosses.Face(f, b)
  local a = o.dead and 0.5 or 1
  f.model:SetAlpha(a); f.icon:SetAlpha(a)
  if f.icon.SetDesaturated then f.icon:SetDesaturated(o.dead and true or false) end
  local k = col(o.back or "bg")
  f.hole:SetVertexColor(k[1], k[2], k[3], 1)
  f.hole:SetShown(not f.round)
  k = col(o.ring or "line")
  f.ring:SetVertexColor(k[1], k[2], k[3], 1)
  local d = max(9, floor(s * 0.34))
  f.dot:SetShown(o.mark ~= nil); f.lock:SetShown(o.mark ~= nil or o.dead == true)
  f.lock:ClearAllPoints(); f.dot:ClearAllPoints()
  f.dot:SetPoint("BOTTOMRIGHT", 2, -2); f.dot:SetSize(d, d)
  if o.dead then
    f.lock:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready"); f.lock:SetSize(d + 4, d + 4); f.lock:SetPoint("BOTTOMRIGHT", 3, -3)
  elseif o.mark then
    k = col(o.mark)
    f.dot:SetVertexColor(k[1], k[2], k[3], 1)
    f.lock:SetTexture(o.lock and "Interface\\PetBattles\\PetBattle-LockIcon" or Q.MEDIA .. "wp_diamond"); f.lock:SetSize(d - 2, d - 2); f.lock:SetPoint("CENTER", f.dot, "CENTER")
  end
  local on = o.fn ~= nil or o.right ~= nil or o.tip ~= nil
  f:EnableMouse(on)
  return f
end
-- the picture of an item, its name coloured by quality; asks the game for it when it isn't loaded
function K.ItemLook(id)
  local name, _, q = Q.GetItemInfo(id)
  if not name and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
  local r = Q.Data and Q.Data.db and Q.Data:Item(id)
  local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or r and r[8] ~= 0 and r[8] or nil
  return name or (Q.GearGuide and Q.GearGuide.Name(id)) or "?", icon or "Interface\\Icons\\INV_Misc_QuestionMark", K.Qual(q or r and r[2] or 1), name ~= nil
end
