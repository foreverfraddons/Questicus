-- Questicus UI kit: rounded dark panels with gold trim, drawn like Command Center.
local Q = Questicus
local T = {}
Q.T = T

local WHITE = "Interface\\Buttons\\WHITE8x8"
T.FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
T.FONT0 = T.FONT
-- Colours follow Command Center's look (its "Horde war-camp" theme by default); with Command Center
-- installed, its current theme is used (T.ApplyCommandCenter, at login).
local function hexc(h, a)
  return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255, a }
end
T.c = {
  bg = hexc("1b120d", 0.95),
  bg2 = hexc("271a12", 0.97),
  line = hexc("6b4a2e", 0.9),
  accent = hexc("e0b04a"),
  gold = hexc("e0b04a"),
  text = hexc("f3e3c3"),
  dim = hexc("b79f80"),
  good = hexc("7fdc5a"),
  bad = { 1, 0.38, 0.32 },
  head1 = hexc("3c1712"), head2 = hexc("1e0f0a"),
}
T.HEX = { accent = "e0b04a", gold = "e0b04a", dim = "b79f80", good = "7fdc5a", bad = "ff6152", white = "f3e3c3" }

local function tohex(c)
  local function b(v) return math.floor(math.max(0, math.min(1, v)) * 255 + 0.5) end
  return ("%02x%02x%02x"):format(b(c[1]), b(c[2]), b(c[3]))
end
T.ToHex = tohex

-- ------------------------------------------------------------------ the look you pick (Options > Look)
-- Everything drawn in a theme colour is remembered (fills, borders, texts, window headers) and
-- recoloured when the look changes: a theme, the borders, the corners, the transparency or a colour of
-- your own from the colour wheel. Q.db.look = { theme, border, square, alpha, colors = { [role] = {r, g, b} } }.
local BASE = {}
for k, v in pairs(T.c) do BASE[k] = { v[1], v[2], v[3], v[4] } end
local function theme(t)
  local out = {}
  for k, h in pairs(t) do local c = hexc(h); out[k] = { c[1], c[2], c[3] } end
  return out
end
T.THEMES = {
  -- (user 2026-12-22: "make the ellesmere theme the main theme ... and the classic questicus can stay")
  { "ellesmere", "EllesmereUI", "Flat dark panels, copper and gold - the way EllesmereUI looks. With EllesmereUI installed: its own colours and font.",
    theme({ bg = "131210", bg2 = "1d1e20", line = "3a3632", accent = "e0a87f", gold = "f0c060", text = "ffffff", dim = "a6a6a6", good = "40ff59", head1 = "0c0b0a", head2 = "070707" }), square = true },
  { "classic", "Classic", "Questicus' warm look - or Command Center's colours when it's installed." },
  { "midnight", "Midnight", nil, theme({ bg = "0c121d", bg2 = "141d2e", line = "2f4a6b", accent = "6cc5ff", gold = "9ed0ff", text = "e6eefc", dim = "8ea3bf", head1 = "1b2a42", head2 = "0e1522" }) },
  { "forest", "Forest", nil, theme({ bg = "0e1810", bg2 = "16241a", line = "3d5c3a", accent = "d9c36a", gold = "d9c36a", text = "e8f0dc", dim = "9db08f", head1 = "22381f", head2 = "101b11" }) },
  { "slate", "Slate", nil, theme({ bg = "151619", bg2 = "1f2125", line = "4a4d55", accent = "e8c66a", gold = "e8c66a", text = "ececec", dim = "9a9da5", head1 = "2b2e34", head2 = "17181b" }) },
  { "ember", "Ember", nil, theme({ bg = "1a0d0c", bg2 = "281412", line = "6e2f26", accent = "ff8a4c", gold = "ffb070", text = "f6e2d6", dim = "b9998c", head1 = "3f1913", head2 = "1d0e0c" }) },
}
T.BORDERS = { { "theme", "Themed" }, { "gold", "Gold" }, { "bright", "Bright" }, { "none", "None" } }
-- the colours you can set yourself (colour wheel), in the order Options shows them
T.ROLES = {
  { "bg", "Background" }, { "bg2", "Panels" }, { "line", "Borders" }, { "head1", "Title bars" },
  { "accent", "Accent" }, { "gold", "Titles" }, { "text", "Text" }, { "dim", "Soft text" },
}
-- windows the transparency applies to (things you look through while playing); the rest stay solid
T.SEE_THROUGH = { QuesticusGuide = true, QuesticusTracker = true, QuesticusCollectibles = true,
  QuesticusDetails = true, QuesticusDungeons = true, QuesticusDungeon = true }
local skinned, allSets, bars = setmetatable({}, { __mode = "k" }), {}, {}
local ccColors
T.CLASSIC = BASE
T.MAIN = "ellesmere"
function T.ThemeKey() return T.Look().theme or T.MAIN end
-- square corners: what you picked, else what the theme has
function T.Square()
  local look = T.Look()
  if look.square ~= nil then return look.square and true or false end
  for _, t in ipairs(T.THEMES) do if t[1] == T.ThemeKey() then return t.square == true end end
  return false
end
function T.Look()
  local db = Q.db
  if not db then return {} end
  db.look = db.look or {}
  return db.look
end
local function keyOf(color)
  if type(color) == "string" then return T.c[color] and color end
  if type(color) ~= "table" then return end
  for k, v in pairs(T.c) do if v == color then return k end end
end
-- remember obj as drawn in T.c[key]; alpha: a fixed alpha, or nil for the key's own
local function skin(obj, color, text, alpha)
  local key = keyOf(color)
  if key and obj then skinned[obj] = { obj = obj, key = key, text = text, a = alpha } end
end
T.Skin = skin
local function near(a, b) return a and b and math.abs(a - b) < 0.02 end
local function same(r, g, b, c) return near(r, c[1]) and near(g, c[2]) and near(b, c[3]) end

-- put the chosen look into T.c (in place: the tables stay the same) and recolour everything drawn
function T.Apply()
  local look = T.Look()
  local src = {}
  for k, v in pairs(BASE) do src[k] = v end
  local th
  for _, t in ipairs(T.THEMES) do if t[1] == T.ThemeKey() then th = t[4] end end
  -- Ellesmere mode: EllesmereUI's look (its accent colour, flat dark panels, its font, square corners)
  local em = Q.Ellesmere and Q.Ellesmere.Look and Q.Ellesmere.Look()
  if em then th = Q.Ellesmere.Colors() end
  for k, v in pairs(th or ccColors or {}) do src[k] = v end
  local mine = type(look.colors) == "table" and look.colors or {}
  for k, v in pairs(mine) do
    if src[k] and type(v) == "table" and v[3] then src[k] = v end
  end
  -- title bars: the darker end of the band follows a colour of your own
  if mine.head1 then local h = mine.head1; src.head2 = { h[1] * 0.5, h[2] * 0.5, h[3] * 0.5 } end
  -- what each key was, so a colour something set on its own (a hover, a selected tab) is left alone
  local old = {}
  for k, v in pairs(T.c) do old[k] = { v[1], v[2], v[3], v[4] } end
  for k, v in pairs(src) do
    local c = T.c[k] or {}
    c[1], c[2], c[3] = v[1], v[2], v[3]
    c[4] = v[4] or (BASE[k] and BASE[k][4]) or nil
    T.c[k] = c
  end
  if T.ThemeKey() == "classic" then
    -- (Highlights picked alone carry on into the titles, like the classic look has them equal)
    if look.colors and look.colors.accent and not look.colors.gold then
      local a = look.colors.accent
      T.c.gold[1], T.c.gold[2], T.c.gold[3] = a[1], a[2], a[3]
    end
  end
  local al = tonumber(look.alpha) or 1
  al = math.max(0.2, math.min(1, al))
  T.alpha = al
  T.c.bg[4] = (BASE.bg[4] or 1) * al
  T.c.bg2[4] = (BASE.bg2[4] or 1) * al
  local bm = look.border
  if bm == "gold" then T.c.line[1], T.c.line[2], T.c.line[3] = T.c.gold[1], T.c.gold[2], T.c.gold[3]
  elseif bm == "bright" then T.c.line[1], T.c.line[2], T.c.line[3], T.c.line[4] = T.c.text[1], T.c.text[2], T.c.text[3], 0.85
  elseif bm == "none" then T.c.line[4] = 0 end
  T.HEX.accent, T.HEX.gold, T.HEX.dim = tohex(T.c.accent), tohex(T.c.gold), tohex(T.c.dim)
  T.HEX.good, T.HEX.white = tohex(T.c.good), tohex(T.c.text)
  for _, e in pairs(skinned) do
    local c, o = T.c[e.key], old[e.key]
    if c and o then
      local get = e.text and e.obj.GetTextColor or e.obj.GetVertexColor
      local r, g, b
      if get then local ok; ok, r, g, b = pcall(get, e.obj) end
      if r == nil or same(r, g, b, o) then
        local a = e.a or c[4] or 1
        if type(e.a) == "function" then a = e.a() end
        if e.text then pcall(e.obj.SetTextColor, e.obj, c[1], c[2], c[3], a)
        else pcall(e.obj.SetVertexColor, e.obj, c[1], c[2], c[3], a) end
      end
    end
  end
  -- font: EllesmereUI's when in Ellesmere mode, else the game's; text drawn already gets it too
  local font = em and Q.Ellesmere.Font() or T.FONT0
  if font and font ~= T.FONT then
    T.FONT = font
    for _, e in pairs(skinned) do
      if e.text and e.obj.GetFont then
        local ok, _, size, flags = pcall(e.obj.GetFont, e.obj)
        if ok and size then pcall(e.obj.SetFont, e.obj, font, size, flags or "") end
      end
    end
  end
  -- corners: rounded (as drawn) or nearly square (always square in Ellesmere mode, as its panels are)
  local square = (T.Square() or em) and true or false
  for _, s in ipairs(allSets) do
    local want = square and math.min(2, s.r0) or s.r0
    if s.r ~= want or s.sq ~= square then s.r, s.sq = want, square; pcall(s.Layout, s) end
  end
  for _, b in ipairs(bars) do pcall(b.paint) end
  if Q.Send and Q.ready then Q:Send("QC_LOOK") end
end
-- take Command Center's current theme colours (when it is installed): the "Classic" look then
function T.ApplyCommandCenter()
  local CC = _G.CommandCenter
  local ok, th = pcall(function() return CC and CC.UI and CC.UI.Theme and CC.UI:Theme() end)
  if not ok or type(th) ~= "table" or not th.bg then return false end
  ccColors = {}
  local function set(k, v) if v then ccColors[k] = { v[1], v[2], v[3] } end end
  set("bg", th.bg); set("bg2", th.panel); set("line", th.edge)
  set("accent", th.gold); set("gold", th.gold); set("text", th.text); set("dim", th.muted); set("good", th.live)
  set("head1", th.head1); set("head2", th.head2)
  T.fromCC = true
  T.Apply()
  return true
end
-- the saved look, as soon as the saved settings are there (before any window is built)
Q:On("ADDON_LOADED", function(name) if name == Q.name and Q.db then T.Apply() end end)
-- a colour of your own from the game's colour picker (a colour wheel); fn(r, g, b) is called live
function T.PickColor(c, fn, undo)
  local CP = ColorPickerFrame
  if not CP then return end
  c = c or { 1, 1, 1 }
  local r0, g0, b0 = c[1], c[2], c[3]
  if CP.SetupColorPickerAndShow then
    CP:SetupColorPickerAndShow({ r = r0, g = g0, b = b0, hasOpacity = false,
      swatchFunc = function() fn(CP:GetColorRGB()) end,
      cancelFunc = function() if undo then undo() else fn(r0, g0, b0) end end })
  else
    CP.hasOpacity = false
    CP.previousValues = { r = r0, g = g0, b = b0 }
    CP.func = function() fn(CP:GetColorRGB()) end
    CP.cancelFunc = function() if undo then undo() else fn(r0, g0, b0) end end
    CP:SetColorRGB(r0, g0, b0)
    CP:Hide(); CP:Show()
  end
  if CP.SetFrameStrata then CP:SetFrameStrata("FULLSCREEN_DIALOG") end
end

local function rgba(t) return t[1], t[2], t[3], t[4] or 1 end

function T.Fill(f, color, layer)
  local tex = f:CreateTexture(nil, layer or "BACKGROUND")
  tex:SetTexture(WHITE)
  tex:SetVertexColor(rgba(color))
  skin(tex, color)
  tex:SetAllPoints()
  return tex
end

-- Rounded corners, the same way Command Center draws them: a 9-slice of Media\rfill (fill) and
-- Media\redge1 / redge2 (border), 64px textures with a 24px corner region.
local RC = 24 / 64
local SLICE = {
  TL = { 0, RC, 0, RC }, T = { RC, 1 - RC, 0, RC }, TR = { 1 - RC, 1, 0, RC },
  L = { 0, RC, RC, 1 - RC }, C = { RC, 1 - RC, RC, 1 - RC }, R = { 1 - RC, 1, RC, 1 - RC },
  BL = { 0, RC, 1 - RC, 1 }, B = { RC, 1 - RC, 1 - RC, 1 }, BR = { 1 - RC, 1, 1 - RC, 1 },
}
T.RADIUS = 6
-- n pixels of the screen in the units of frame f: a thinner line falls between two pixels and is gone on one side or the other
-- (user 2026-12-24: "clean up the borders of boxes")
local function scaleOf(f)
  local s = f and f.GetEffectiveScale and f:GetEffectiveScale()
  return type(s) == "number" and not Q.Secret(s) and s > 0 and s or 1
end
function T.Px(n, f)
  local _, h = nil, nil
  if GetPhysicalScreenSize then _, h = GetPhysicalScreenSize() end
  local one = 768 / (type(h) == "number" and h > 0 and h or 768) / scaleOf(f)
  return math.max(1, math.floor((n or 1) / one + 0.5)) * one
end
-- a set of 9 textures that acts like one: :SetVertexColor, :Show, :Hide, :SetShown. Square corners (sq): the picture isn't pressed
-- into two units, a border is four plain lines of whole pixels and a fill one plain surface.
local Set = {}
Set.__index = Set
local LINES = { T = true, B = true, L = true, R = true }
function Set:Uses(k) if not self.sq then return true end if self.p.C then return k == "C" end return LINES[k] == true end
function Set:SetVertexColor(r, g, b, a)
  -- (the window got another size by its scale: a pixel is something else now)
  if self.sq and not self.p.C and scaleOf(self.f) ~= self.scale then self:Layout() end
  for _, t in pairs(self.p) do t:SetVertexColor(r, g, b, a or 1) end
end
function Set:SetShown(on) self.on = on and true or false; for k, t in pairs(self.p) do t:SetShown(self.on and self:Uses(k)) end end
function Set:Show() self:SetShown(true) end
function Set:Hide() self:SetShown(false) end
function Set:GetVertexColor() local t = self.p.TL or self.p.T; if t then return t:GetVertexColor() end end
function Set:Layout()
  local f, r, i, p = self.f, self.r, self.inset, self.p
  self.scale = scaleOf(f)
  if self.sq ~= self.was then
    self.was = self.sq
    for k, t in pairs(p) do
      if self.sq then t:SetTexture(WHITE); t:SetTexCoord(0, 1, 0, 1)
      else local tc = SLICE[k]; t:SetTexture(Q.MEDIA .. self.file); t:SetTexCoord(tc[1], tc[2], tc[3], tc[4]) end
    end
    self:SetShown(self.on)
  end
  if self.sq then
    for k, t in pairs(p) do if self:Uses(k) then t:ClearAllPoints() end end
    if p.C then p.C:SetPoint("TOPLEFT", f, "TOPLEFT", i, -i); p.C:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -i, i) return end
    local th = T.Px(self.thick, f)
    p.T:SetPoint("TOPLEFT", f, "TOPLEFT", i, -i); p.T:SetPoint("TOPRIGHT", f, "TOPRIGHT", -i, -i); p.T:SetHeight(th)
    p.B:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", i, i); p.B:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -i, i); p.B:SetHeight(th)
    -- (between the two: see-through corners aren't drawn twice)
    p.L:SetPoint("TOPLEFT", f, "TOPLEFT", i, -i - th); p.L:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", i, i + th); p.L:SetWidth(th)
    p.R:SetPoint("TOPRIGHT", f, "TOPRIGHT", -i, -i - th); p.R:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -i, i + th); p.R:SetWidth(th)
    return
  end
  local w, h = f:GetWidth() or 0, f:GetHeight() or 0
  if w > 0 and h > 0 then r = math.max(1, math.min(r, math.floor(math.min(w, h) / 2))) end
  local function P(t, ...) if t then t:ClearAllPoints(); t:SetPoint(...) end end
  P(p.TL, "TOPLEFT", f, "TOPLEFT", i, -i); p.TL:SetSize(r, r)
  P(p.TR, "TOPRIGHT", f, "TOPRIGHT", -i, -i); p.TR:SetSize(r, r)
  P(p.BL, "BOTTOMLEFT", f, "BOTTOMLEFT", i, i); p.BL:SetSize(r, r)
  P(p.BR, "BOTTOMRIGHT", f, "BOTTOMRIGHT", -i, i); p.BR:SetSize(r, r)
  for _, k in ipairs({ "T", "B", "L", "R", "C" }) do if p[k] then p[k]:ClearAllPoints() end end
  p.T:SetPoint("TOPLEFT", p.TL, "TOPRIGHT"); p.T:SetPoint("BOTTOMRIGHT", p.TR, "BOTTOMLEFT")
  p.B:SetPoint("TOPLEFT", p.BL, "TOPRIGHT"); p.B:SetPoint("BOTTOMRIGHT", p.BR, "BOTTOMLEFT")
  p.L:SetPoint("TOPLEFT", p.TL, "BOTTOMLEFT"); p.L:SetPoint("BOTTOMRIGHT", p.BL, "TOPRIGHT")
  p.R:SetPoint("TOPLEFT", p.TR, "BOTTOMLEFT"); p.R:SetPoint("BOTTOMRIGHT", p.BR, "TOPRIGHT")
  if p.C then p.C:SetPoint("TOPLEFT", p.TL, "BOTTOMRIGHT"); p.C:SetPoint("BOTTOMRIGHT", p.BR, "TOPLEFT") end
end
local function slices(f, file, layer, sub, radius, inset, noCenter)
  local s = setmetatable({ f = f, r = radius or T.RADIUS, inset = inset or 0, p = {}, file = file, thick = file == "redge2" and 2 or 1, on = true, was = false }, Set)
  for k, tc in pairs(SLICE) do
    if not (noCenter and k == "C") then
      local t = f:CreateTexture(nil, layer, nil, sub)
      t:SetTexture(Q.MEDIA .. file)
      t:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
      s.p[k] = t
    end
  end
  s.r0 = s.r
  s.sq = (T.Square() or Q.Ellesmere and Q.Ellesmere.Look and Q.Ellesmere.Look()) and true or false
  if s.sq then s.r = math.min(2, s.r0) end
  allSets[#allSets + 1] = s
  s:Layout()
  if f.HookScript then f:HookScript("OnSizeChanged", function() s:Layout() end) end
  return s
end
T.Slices = slices
-- the lines measured again: a window got another scale (only those it changed), or the screen another size (all)
function T.Measure(all)
  for _, s in ipairs(allSets) do if s.sq and not s.p.C and (all or scaleOf(s.f) ~= s.scale) then pcall(s.Layout, s) end end
end
for _, e in ipairs({ "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do Q:On(e, function() Q.Throttle("pixels", 0.5, function() T.Measure(true) end) end) end
-- a window's scale: always through here, for the lines in it
function T.Scale(f, v)
  local was = f.GetScale and f:GetScale()
  f:SetScale(v)
  if type(was) ~= "number" or math.abs(was - v) > 0.001 then Q.Throttle("measure", 0.05, function() T.Measure() end) end
end

-- rounded fill (returns a set that takes SetVertexColor like a texture)
function T.RFill(f, color, radius, layer, sub, inset)
  local s = slices(f, "rfill", layer or "BACKGROUND", sub or -8, radius, inset)
  s:SetVertexColor(rgba(color))
  skin(s, color)
  return s
end

-- rounded border (thick = 2 for windows, like Command Center)
function T.Border(f, color, radius, thick)
  local s = slices(f, (thick and thick >= 2) and "redge2" or "redge1", "BORDER", 7,
    radius or ((thick and thick >= 2) and 8 or T.RADIUS), 0, true)
  s:SetVertexColor(rgba(color or T.c.line))
  skin(s, color or T.c.line)
  f.__border = { s }
  return s
end

function T.SetBorderColor(f, r, g, b, a)
  for _, l in ipairs(f.__border or {}) do l:SetVertexColor(r, g, b, a or 1) end
end

-- Text on Questicus' own labels goes through the language pack: a label set to an English phrase
-- (or lines of them) shows the translation. Text put together from pieces is translated by the caller.
local function tr(s)
  local L = Q.L
  if type(s) ~= "string" or not L or s == "" then return s end
  local t = L[s]
  if t ~= s or not s:find("\n", 1, true) then return t end
  return (s:gsub("[^\n]+", function(line) return L[line] end))
end
T.Translate = tr
local function trSetText(self, s, ...) return self.__SetText(self, tr(s), ...) end

function T.Text(parent, size, color, flags)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  if not fs.__SetText then fs.__SetText = fs.SetText; fs.SetText = trSetText end
  fs:SetFont(T.FONT, size or 12, flags or "")
  fs:SetTextColor(rgba(color or T.c.text))
  skin(fs, color or T.c.text, true)
  fs:SetJustifyH("LEFT")
  fs:SetShadowColor(0, 0, 0, 0.8)
  fs:SetShadowOffset(1, -1)
  return fs
end

-- movable window with a title bar; saved position in `store` ({point, x, y})
function T.Window(name, w, h, title, store)
  local f = CreateFrame("Frame", name, UIParent)
  f:SetSize(w, h)
  f.w0, f.h0, f.host = w, h, false
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  -- soft drop shadow, rounded body, thick theme trim and a black hairline outside (Command Center look)
  local sh = CreateFrame("Frame", nil, f)
  sh:SetPoint("TOPLEFT", -18, 18); sh:SetPoint("BOTTOMRIGHT", 18, -20)
  sh:SetFrameLevel(math.max(0, (f:GetFrameLevel() or 1) - 1))
  local st = sh:CreateTexture(nil, "BACKGROUND")
  st:SetAllPoints(); st:SetTexture(Q.MEDIA .. "glow"); st:SetVertexColor(0, 0, 0, 0.7)
  f.shadow = sh
  -- the body: solid, or (windows you look through while playing) as see-through as you set it
  local see = name and T.SEE_THROUGH[name]
  local function bodyAlpha() return see and 0.97 * (T.alpha or 1) or 0.97 end
  f.bg = T.RFill(f, { T.c.bg[1], T.c.bg[2], T.c.bg[3], bodyAlpha() }, 8)
  skin(f.bg, T.c.bg, nil, bodyAlpha)
  T.Border(f, T.c.line, 8, 2)
  local outer = CreateFrame("Frame", nil, f)
  outer:SetPoint("TOPLEFT", -1, 1); outer:SetPoint("BOTTOMRIGHT", 1, -1)
  slices(outer, "redge1", "BORDER", 6, 9, 0, true):SetVertexColor(0, 0, 0, 1)
  f.outer = outer
  local bar = CreateFrame("Frame", nil, f)
  bar:SetPoint("TOPLEFT"); bar:SetPoint("TOPRIGHT"); bar:SetHeight(24)
  -- header band: rounded top row + gradient body
  local h1, h2 = T.c.head1 or T.c.bg2, T.c.head2 or T.c.bg
  local cap = slices(bar, "rfill", "ARTWORK", 0, 6, 2)
  -- (always the rounded pieces: with square corners they are away and the band begins at the top)
  cap.sq, cap.r = false, cap.r0
  cap:Layout()
  for _, k in ipairs({ "L", "C", "R", "BL", "B", "BR" }) do cap.p[k]:Hide() end
  for _, k in ipairs({ "TL", "T", "TR" }) do cap.p[k]:SetVertexColor(h1[1], h1[2], h1[3], 1) end
  cap.Layout = function() end   -- only the top row is used: keep it as built
  local bt = bar:CreateTexture(nil, "ARTWORK")
  bt:SetTexture(WHITE); bt:SetVertexColor(rgba(T.c.bg2))
  bt:SetPoint("TOPLEFT", 2, -8); bt:SetPoint("BOTTOMRIGHT", -2, 0)
  if CreateColor and bt.SetGradient then
    pcall(bt.SetGradient, bt, "VERTICAL", CreateColor(h2[1], h2[2], h2[3], 1), CreateColor(h1[1], h1[2], h1[3], 1))
  end
  local acc = bar:CreateTexture(nil, "OVERLAY")
  acc:SetTexture(WHITE); acc:SetVertexColor(T.c.line[1], T.c.line[2], T.c.line[3], 1); acc:SetHeight(1)
  acc:SetPoint("BOTTOMLEFT", 2, 0); acc:SetPoint("BOTTOMRIGHT", -2, 0)
  -- (the header is repainted when the look changes)
  local function paint()
    local a = see and (T.alpha or 1) or 1
    local t1, t2 = T.c.head1 or T.c.bg2, T.c.head2 or T.c.bg
    for _, k in ipairs({ "TL", "T", "TR" }) do cap.p[k]:SetVertexColor(t1[1], t1[2], t1[3], a) end
    bt:SetVertexColor(T.c.bg2[1], T.c.bg2[2], T.c.bg2[3], a)
    if CreateColor and bt.SetGradient then
      pcall(bt.SetGradient, bt, "VERTICAL", CreateColor(t2[1], t2[2], t2[3], a), CreateColor(t1[1], t1[2], t1[3], a))
    end
    acc:SetVertexColor(T.c.line[1], T.c.line[2], T.c.line[3], T.c.line[4] or 1)
    local sq = T.Square() or Q.Ellesmere and Q.Ellesmere.Look and Q.Ellesmere.Look() or false
    for _, k in ipairs({ "TL", "T", "TR" }) do cap.p[k]:SetShown(not sq) end
    bt:SetPoint("TOPLEFT", 2, sq and -2 or -8)
  end
  f.cap, f.band = cap, bt
  bars[#bars + 1] = { paint = paint }
  paint()
  f.title = T.Text(bar, 13, T.c.gold)
  f.title:SetPoint("LEFT", 12, 0)
  f.title:SetText(Q.L[title or ""])
  f.bar = bar
  bar:EnableMouse(true)
  bar:RegisterForDrag("LeftButton")
  bar:SetScript("OnDragStart", function() if not (store and store.locked) then f:StartMoving() end end)
  bar:SetScript("OnDragStop", function()
    f:StopMovingOrSizing()
    if store then
      local p, _, _, x, y = f:GetPoint()
      store.at = { p, x, y }
    end
  end)
  local close = CreateFrame("Button", nil, bar)
  close:SetSize(20, 20)
  close.icon = close:CreateTexture(nil, "ARTWORK")
  close.icon:SetSize(12, 12); close.icon:SetPoint("CENTER")
  close.icon:SetTexture(Q.MEDIA .. "i_close"); close.icon:SetVertexColor(rgba(T.c.dim))
  close:SetPoint("RIGHT", -5, 0)
  close:SetScript("OnEnter", function(s) s.icon:SetVertexColor(rgba(T.c.gold)) end)
  close:SetScript("OnLeave", function(s) s.icon:SetVertexColor(rgba(T.c.dim)) end)
  close:SetScript("OnClick", function() f:Hide() end)
  f.close = close
  if store and store.at then
    f:SetPoint(store.at[1], UIParent, store.at[1], store.at[2], store.at[3])
  else
    f:SetPoint("CENTER")
  end
  return f
end

-- a window put inside another one (host): without its own title bar, frame and shadow; host nil = a window again
function T.Embed(f, host)
  host = host or false
  if f.host == host then return end
  f.host = host
  local on = host ~= false
  for _, p in ipairs({ f.shadow, f.outer, f.bar }) do p:SetShown(not on) end
  f.bg:SetShown(not on)
  for _, b in ipairs(f.__border or {}) do b:SetShown(not on) end
  f:SetParent(on and host or UIParent)
  f:SetClampedToScreen(not on)
  -- (it reaches up over the title bar of the window it is in: that one is moved there, not this)
  f:EnableMouse(not on)
  f:ClearAllPoints()
  if on then
    f:SetFrameStrata(host:GetFrameStrata() or "HIGH")
    f:SetFrameLevel((host:GetFrameLevel() or 1) + 2)
    f:SetPoint("TOPLEFT", host, "TOPLEFT", -10, 32)
    f:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 10, -8)
  else
    f:SetFrameStrata("DIALOG")
    f:SetSize(f.w0 or 640, f.h0 or 520)
    f:SetPoint("CENTER")
  end
end

function T.Button(parent, text, w, h)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w or 90, h or 22)
  b.bg = T.RFill(b, T.c.bg2)
  T.Border(b, T.c.line)
  b.label = T.Text(b, 12, T.c.gold)
  b.label:SetPoint("CENTER")
  b.label:SetJustifyH("CENTER")
  b.label:SetText(Q.L[text or ""])
  b:SetScript("OnEnter", function(s)
    T.SetBorderColor(s, rgba(T.c.accent))
    s.label:SetTextColor(rgba(T.c.text))
    if s.tip then
      GameTooltip:SetOwner(s, "ANCHOR_TOP")
      GameTooltip:SetText(Q.L[s.tip], 1, 1, 1, 1, true)
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function(s)
    T.SetBorderColor(s, T.c.line[1], T.c.line[2], T.c.line[3], 1)
    s.label:SetTextColor(rgba(T.c.gold))
    GameTooltip:Hide()
  end)
  function b:SetText(t) self.label:SetText(Q.L[t]) end
  return b
end

-- icon-only button (texture path or file id)
function T.IconButton(parent, icon, size, tip)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(size or 18, size or 18)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetAllPoints()
  b.icon:SetTexture(icon)
  b:SetHighlightTexture(WHITE)
  local hl = b:GetHighlightTexture()
  if hl then hl:SetVertexColor(1, 1, 1, 0.15) end
  b.tip = tip
  b:SetScript("OnEnter", function(s)
    if s.tip then
      GameTooltip:SetOwner(s, "ANCHOR_TOP")
      GameTooltip:SetText(Q.L[s.tip], 1, 1, 1, 1, true)
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

function T.Check(parent, text, get, set, tip)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(260, 20)
  local box = CreateFrame("Frame", nil, b)
  box:SetSize(14, 14); box:SetPoint("LEFT", 0, 0)
  T.RFill(box, { T.c.bg[1] * 0.6, T.c.bg[2] * 0.6, T.c.bg[3] * 0.6, 1 }, 4)
  T.Border(box, T.c.line, 4)
  local tick = T.RFill(box, T.c.accent, 3, "OVERLAY", 0, 3)
  b.label = T.Text(b, 12)
  b.label:SetPoint("LEFT", box, "RIGHT", 8, 0)
  b.label:SetText(Q.L[text])
  b.tip = tip
  function b:Refresh() tick:SetShown(get() and true or false) end
  b:SetScript("OnClick", function(s) set(not get()); s:Refresh() end)
  b:SetScript("OnEnter", function(s)
    if s.tip then
      GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
      GameTooltip:SetText(Q.L[s.tip], 1, 1, 1, 1, true)
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  b:Refresh()
  return b
end

-- a row of mutually exclusive options: opts = { {value, label, tip}, ... }
function T.Segments(parent, opts, get, set, w)
  local f = CreateFrame("Frame", nil, parent)
  local bw = w or 96
  f:SetSize(bw * #opts + 4 * (#opts - 1), 24)
  f.buttons = {}
  local function refresh()
    for _, b in ipairs(f.buttons) do
      local on = get() == b.value
      local a, p2 = T.c.accent, T.c.bg2
      if on then b.bg:SetVertexColor(a[1] * 0.45, a[2] * 0.45, a[3] * 0.45, 1) else b.bg:SetVertexColor(p2[1], p2[2], p2[3], 1) end
      b.label:SetTextColor(on and 1 or 0.8, on and 1 or 0.82, on and 1 or 0.86)
    end
  end
  for i, o in ipairs(opts) do
    local b = T.Button(f, o[2], bw, 24)
    b:SetPoint("LEFT", (i - 1) * (bw + 4), 0)
    b.value, b.tip = o[1], o[3]
    b:SetScript("OnClick", function() set(o[1]); refresh() end)
    f.buttons[i] = b
  end
  f.Refresh = refresh
  refresh()
  return f
end

-- big clickable card: icon, title, description; used by the survey
function T.Card(parent, w, h, icon, title, desc)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h)
  b.bg = T.RFill(b, T.c.bg2, 8)
  T.Border(b, T.c.line, 8)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetSize(36, 36)
  b.icon:SetPoint("TOPLEFT", 10, -10)
  b.icon:SetTexture(icon)
  b.title = T.Text(b, 14, T.c.gold)
  b.title:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 10, -2)
  b.title:SetPoint("RIGHT", -8, 0)
  b.title:SetText(Q.L[title])
  b.desc = T.Text(b, 11, T.c.dim)
  b.desc:SetPoint("TOPLEFT", b.title, "BOTTOMLEFT", 0, -4)
  b.desc:SetPoint("BOTTOMRIGHT", -8, 8)
  b.desc:SetJustifyV("TOP")
  b.desc:SetText(Q.L[desc])
  function b:SetSelected(on)
    self.selected = on
    if on then
      T.SetBorderColor(self, rgba(T.c.accent))
      local a = T.c.accent
      self.bg:SetVertexColor(a[1] * 0.3, a[2] * 0.3, a[3] * 0.3, 1)
    else
      T.SetBorderColor(self, T.c.line[1], T.c.line[2], T.c.line[3], 1)
      self.bg:SetVertexColor(rgba(T.c.bg2))
    end
  end
  b:SetScript("OnEnter", function(s) if not s.selected then T.SetBorderColor(s, T.c.text[1], T.c.text[2], T.c.text[3], 0.8) end end)
  b:SetScript("OnLeave", function(s) s:SetSelected(s.selected) end)
  return b
end

-- a slider: lo..hi in steps; fmt(v) gives the text beside it (a percentage by default)
function T.Slider(parent, lo, hi, step, get, set, fmt, w)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize((w or 180) + 50, 20)
  fmt = fmt or function(v) return ("%d%%"):format(math.floor(v * 100 + 0.5)) end
  local s = CreateFrame("Slider", nil, f)
  s:SetOrientation("HORIZONTAL")
  s:SetSize(w or 180, 16)
  s:SetPoint("LEFT", 0, 0)
  s:EnableMouse(true)
  local track = s:CreateTexture(nil, "BACKGROUND")
  track:SetTexture(WHITE)
  track:SetVertexColor(T.c.line[1], T.c.line[2], T.c.line[3], 0.9)
  track:SetHeight(4)
  track:SetPoint("LEFT"); track:SetPoint("RIGHT")
  skin(track, T.c.line)
  s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
  local th = s.GetThumbTexture and s:GetThumbTexture()
  if th and th.SetSize then th:SetSize(22, 22) end
  s:SetMinMaxValues(lo, hi)
  s:SetValueStep(step)
  if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
  local v = T.Text(f, 11, T.c.gold)
  v:SetPoint("LEFT", s, "RIGHT", 8, 0)
  local busy
  s:SetScript("OnValueChanged", function(_, val)
    if busy or type(val) ~= "number" then return end
    val = math.floor(val / step + 0.5) * step
    v:SetText(fmt(val))
    if math.abs((get() or 0) - val) > 0.0001 then set(val) end
  end)
  f.slider = s
  function f.Refresh() busy = true; s:SetValue(get() or lo); busy = nil; v:SetText(fmt(get() or lo)) end
  f.Refresh()
  return f
end

-- a colour swatch: shows get() ({r, g, b}); left-click opens the colour wheel, right-click = reset();
-- snapshot() (optional) returns a function that puts things back as they were when the wheel's Cancel is hit
function T.Swatch(parent, label, get, set, reset, w, snapshot)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w or 104, 22)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  local box = CreateFrame("Frame", nil, b)
  box:SetSize(20, 20); box:SetPoint("LEFT", 0, 0)
  local chk = box:CreateTexture(nil, "BACKGROUND")
  chk:SetTexture(WHITE); chk:SetVertexColor(0, 0, 0, 1); chk:SetAllPoints()
  b.color = box:CreateTexture(nil, "ARTWORK")
  b.color:SetTexture(WHITE)
  b.color:SetPoint("TOPLEFT", 2, -2); b.color:SetPoint("BOTTOMRIGHT", -2, 2)
  T.Border(box, T.c.line, 3)
  b.label = T.Text(b, 11)
  b.label:SetPoint("LEFT", box, "RIGHT", 6, 0)
  b.label:SetText(Q.L[label])
  function b:Refresh()
    local c = get() or { 1, 1, 1 }
    self.color:SetVertexColor(c[1], c[2], c[3], 1)
  end
  b:SetScript("OnClick", function(s, btn)
    if btn == "RightButton" then
      if reset then reset(); s:Refresh() end
      return
    end
    local undo = snapshot and snapshot()
    T.PickColor(get(), function(r, g, bl) set(r, g, bl); s:Refresh() end, undo and function() undo(); s:Refresh() end)
  end)
  b:SetScript("OnEnter", function(s)
    GameTooltip:SetOwner(s, "ANCHOR_TOP")
    GameTooltip:SetText(Q.L[label], 1, 1, 1)
    GameTooltip:AddLine(Q.L["Click: pick a colour on the colour wheel"], 0.8, 0.8, 0.8)
    if reset then GameTooltip:AddLine(Q.L["Right-click: back to the theme's colour"], 0.8, 0.8, 0.8) end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  b:Refresh()
  return b
end

-- simple horizontal progress bar
function T.Bar(parent, w, h)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(w, h)
  T.RFill(f, { T.c.bg[1] * 0.5, T.c.bg[2] * 0.5, T.c.bg[3] * 0.5, 1 }, math.max(1, math.floor(h / 2)))
  f.fill = f:CreateTexture(nil, "ARTWORK")
  f.fill:SetTexture(WHITE)
  f.fill:SetVertexColor(rgba(T.c.accent))
  skin(f.fill, T.c.accent)             -- (follows the look: theme, your colours, Ellesmere mode)
  f.fill:SetPoint("TOPLEFT"); f.fill:SetPoint("BOTTOMLEFT")
  function f:SetValue(p)
    p = math.max(0, math.min(1, p or 0))
    self.fill:SetWidth(math.max(0.001, (self:GetWidth() or w) * p))
  end
  f:SetValue(0)
  return f
end

-- Command Center is loaded before Questicus (OptionalDeps): use its colours from the start
T.ApplyCommandCenter()
