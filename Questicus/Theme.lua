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
-- your own from the colour wheel. Q.db.look = { theme, border, corners, alpha, colors = { [role] = {r, g, b} } }.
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
    theme({ bg = "131210", bg2 = "1d1e20", line = "3a3632", accent = "e0a87f", gold = "f0c060", text = "ffffff", dim = "a6a6a6", good = "40ff59", head1 = "0c0b0a", head2 = "070707" }), corners = "slight" },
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
local roundIcons, corners = {}, nil          -- (icons with rounded corners; the corners drawn now)
local ccColors
T.CLASSIC = BASE
T.MAIN = "ellesmere"
function T.ThemeKey() return T.Look().theme or T.MAIN end
-- the corners: what you picked, else what the theme has. "slight" (user 2026-12-24: "add a slight rounding to all corners across the whole
-- addon, I don't like the sharp corners look"), "round" or "square"
T.CORNERS = { { "slight", "Slight" }, { "round", "Rounded" }, { "square", "Square" } }
function T.Corners()
  local look = T.Look()
  for _, c in ipairs(T.CORNERS) do if look.corners == c[1] then return c[1] end end
  -- (a choice from before there were three)
  if look.square ~= nil then return look.square and "square" or "round" end
  if Q.Ellesmere and Q.Ellesmere.Look and Q.Ellesmere.Look() then return "slight" end
  for _, t in ipairs(T.THEMES) do if t[1] == T.ThemeKey() then return t.corners or "round" end end
  return "round"
end
function T.SetCorners(v) local look = T.Look(); look.corners, look.square = v, nil end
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
  -- Ellesmere mode: EllesmereUI's look (its accent colour, flat dark panels, its font)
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
  -- corners
  corners = T.Corners()
  for _, s in ipairs(allSets) do pcall(s.Layout, s) end
  for _, m in pairs(roundIcons) do T.RoundIcon(m.icon, m.edge, m.plain) end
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

-- A box with rounded corners is put together from pieces. A fill: four corners, a strip between the upper two, one between the lower two, and
-- the middle. A border: four plain lines of whole screen pixels and four arcs just as thick. Media/corners (tools/draw_corners.py) has every
-- corner from 1 to 24 pixels in its own size (a column each; first row filled, then arcs 1 to 7 pixels thick), so a corner is drawn pixel for
-- pixel: nothing is blurred, no side goes missing. (Bigger ones: the 24 enlarged; its rim keeps what's beside it out.)
local MOST = 24
local FLIP = { TL = { false, false }, TR = { true, false }, BL = { false, true }, BR = { true, true } }
local FILL, EDGE = { "C", "T", "B", "TL", "TR", "BL", "BR" }, { "T", "B", "L", "R", "TL", "TR", "BL", "BR" }
T.RADIUS = 6
-- n pixels of the screen in the units of frame f: a thinner line falls between two pixels and is gone on one side or the other
-- (user 2026-12-24: "clean up the borders of boxes")
local function scaleOf(f)
  local s = f and f.GetEffectiveScale and f:GetEffectiveScale()
  return type(s) == "number" and not Q.Secret(s) and s > 0 and s or 1
end
local function pixel(f)
  local _, h = nil, nil
  if GetPhysicalScreenSize then _, h = GetPhysicalScreenSize() end
  return 768 / (type(h) == "number" and h > 0 and h or 768) / scaleOf(f)
end
function T.Px(n, f)
  local one = pixel(f)
  return math.max(1, math.floor((n or 1) / one + 0.5)) * one
end
-- a set of textures that acts like one: :SetVertexColor, :Show, :Hide, :SetShown
local Set = {}
Set.__index = Set
function Set:Uses(k) if self.n > 0 then return true end if self.fill then return k == "C" end return #k == 1 end
function Set:SetVertexColor(r, g, b, a)
  -- (the window got another size by its scale: a pixel is something else now)
  if scaleOf(self.f) ~= self.scale then self:Layout() end
  for _, t in pairs(self.p) do t:SetVertexColor(r, g, b, a or 1) end
end
function Set:SetAlpha(a) for _, t in pairs(self.p) do t:SetAlpha(a) end end
function Set:SetShown(on) self.on = on and true or false; for k, t in pairs(self.p) do t:SetShown(self.on and self:Uses(k)) end end
function Set:Show() self:SetShown(true) end
function Set:Hide() self:SetShown(false) end
function Set:GetVertexColor() local t = self.p.C or self.p.T; if t then return t:GetVertexColor() end end
-- how round, in the frame's units
function Set:Radius()
  corners = corners or T.Corners()
  if corners == "square" then return 0 elseif corners == "slight" then return self.r0 >= 9 and 5 or math.min(4, self.r0) end
  return self.r0
end
function Set:Layout()
  local f, i, p = self.f, self.inset, self.p
  -- (px: a pixel of the screen; one: a thin line, on a big screen two or three of them)
  local px, r = pixel(f), self:Radius()
  -- (three at most: the arcs of a thick border go up to 7 pixels)
  local k = math.min(3, math.floor(T.Px(1, f) / px + 0.5))
  local one = k * px
  -- (in screen pixels; a small box: no more than half of it)
  local n = r > 0 and math.max(2 * k, math.floor(r / px + 0.5)) or 0
  local w, h = f:GetWidth(), f:GetHeight()
  if type(w) == "number" and type(h) == "number" and not Q.Secret(w) and not Q.Secret(h) and w > 0 and h > 0 then
    n = math.max(0, math.min(n, math.floor((math.min(w, h) / 2 - i) / px + 0.001)))
    if n < 2 * k then n = 0 end
  end
  -- (its pieces hang on the frame's sides: another size alone changes nothing)
  local scale = scaleOf(f)
  if self.n == n and self.scale == scale and self.one == one then return end
  self.n, self.scale, self.one = n, scale, one
  r = n * px
  self.rr = r
  local lines = n > 0 and n <= self.thick * k and 1 or self.thick
  local th = lines * one
  local m = math.max(1, math.min(n, MOST))
  local row = self.fill and 0 or math.max(1, math.min(7, math.floor(lines * k * m / math.max(n, 1) + 0.5)))
  local u0, v0 = (m * (m - 1) / 2 + 2 * (m - 1) + 1) / 512, (row * 32 + 1) / 256
  local u1, v1 = u0 + m / 512, v0 + m / 256
  for part, t in pairs(p) do
    t:ClearAllPoints()
    if FLIP[part] and n > 0 then
      local x, y = FLIP[part][1], FLIP[part][2]
      t:SetTexCoord(x and u1 or u0, x and u0 or u1, y and v1 or v0, y and v0 or v1)
      t:SetSize(r, r)
    end
  end
  if n > 0 then
    p.TL:SetPoint("TOPLEFT", f, "TOPLEFT", i, -i); p.TR:SetPoint("TOPRIGHT", f, "TOPRIGHT", -i, -i)
    p.BL:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", i, i); p.BR:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -i, i)
  end
  if self.fill then
    p.C:SetPoint("TOPLEFT", f, "TOPLEFT", i, -i - r); p.C:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -i, i + r)
    p.T:SetPoint("TOPLEFT", f, "TOPLEFT", i + r, -i); p.T:SetPoint("TOPRIGHT", f, "TOPRIGHT", -i - r, -i); p.T:SetHeight(math.max(one, r))
    p.B:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", i + r, i); p.B:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -i - r, i); p.B:SetHeight(math.max(one, r))
  else
    -- (square: the lines at the sides stand between the other two, see-through corners aren't drawn twice)
    local e = n > 0 and r or th
    local x = n > 0 and r or 0
    p.T:SetPoint("TOPLEFT", f, "TOPLEFT", i + x, -i); p.T:SetPoint("TOPRIGHT", f, "TOPRIGHT", -i - x, -i); p.T:SetHeight(th)
    p.B:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", i + x, i); p.B:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -i - x, i); p.B:SetHeight(th)
    p.L:SetPoint("TOPLEFT", f, "TOPLEFT", i, -i - e); p.L:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", i, i + e); p.L:SetWidth(th)
    p.R:SetPoint("TOPRIGHT", f, "TOPRIGHT", -i, -i - e); p.R:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -i, i + e); p.R:SetWidth(th)
  end
  self:SetShown(self.on)
end
-- kind: "fill", or how many pixels thick the border is
-- on: the frame that draws it, where f is only the place
local function slices(f, kind, layer, sub, radius, inset, on)
  local fill = kind == "fill"
  local s = setmetatable({ f = f, r0 = radius or T.RADIUS, inset = inset or 0, p = {}, fill = fill, thick = fill and 1 or kind, on = true, n = -1 }, Set)
  for _, k in ipairs(fill and FILL or EDGE) do
    local t = (on or f):CreateTexture(nil, layer, nil, sub)
    t:SetTexture(FLIP[k] and Q.MEDIA .. "corners" or WHITE)
    s.p[k] = t
  end
  allSets[#allSets + 1] = s
  s:Layout()
  if f.HookScript then f:HookScript("OnSizeChanged", function() s:Layout() end) end
  return s
end
T.Slices = slices
-- the lines measured again: a window got another scale (only those it changed), or the screen another size (all)
function T.Measure(all)
  for _, s in ipairs(allSets) do if all or scaleOf(s.f) ~= s.scale then pcall(s.Layout, s) end end
  T.PicsAgain()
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
  local s = slices(f, "fill", layer or "BACKGROUND", sub or -8, radius, inset)
  s:SetVertexColor(rgba(color))
  skin(s, color)
  return s
end

-- a row or button lights up under the mouse: rounded too; returns the set (its colour can be changed)
function T.Glow(f, alpha, radius, inset)
  local s = slices(f, "fill", "HIGHLIGHT", 0, radius or 4, inset)
  s:SetVertexColor(1, 1, 1, alpha or 0.07)
  return s
end

-- rounded border (thick = 2 for windows, like Command Center)
function T.Border(f, color, radius, thick)
  local s = slices(f, thick and thick >= 2 and 2 or 1, "BORDER", 7, radius or ((thick and thick >= 2) and 8 or T.RADIUS), 0)
  s:SetVertexColor(rgba(color or T.c.line))
  skin(s, color or T.c.line)
  f.__border = { s }
  return s
end

-- an icon with an edge of its own: rounded corners by a mask as big as it is. Called again when the corners change; does nothing twice
local MASK = Q.MEDIA .. "box"
-- the part of its picture an icon shows: always through here for a rounded one (the client doesn't let it change under a mask)
function T.IconCoord(icon, l, r, t, b)
  local e = roundIcons[icon]
  if not e then icon:SetTexCoord(l, r, t, b); return end
  local c = e.coord
  if c and c[1] == l and c[2] == r and c[3] == t and c[4] == b then return end
  local on = e.on
  if on and pcall(icon.RemoveMaskTexture, icon, e.mask) then e.on = false end
  if pcall(icon.SetTexCoord, icon, l, r, t, b) then e.coord = { l, r, t, b } end
  if on and not e.on and pcall(icon.AddMaskTexture, icon, e.mask) then e.on = true end
end
-- (a small plain square: rounded the same way)
function T.BoxTexture() corners = corners or T.Corners(); return corners == "square" and WHITE or MASK end
-- edge: the black square behind it; plain: this time without (a board's pictures are used again for other things)
function T.RoundIcon(icon, edge, plain)
  local e = roundIcons[icon]
  edge = edge or e and e.edge
  if edge then edge:SetTexture(T.BoxTexture()) end
  if not e then
    if plain then return end
    local f = icon.GetParent and icon:GetParent()
    if not (f and f.CreateMaskTexture and icon.AddMaskTexture) then return end
    local ok, m = pcall(f.CreateMaskTexture, f)
    if not ok or not m or not pcall(m.SetTexture, m, MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE") then return end
    m:SetAllPoints(icon)
    e = { icon = icon, mask = m, on = false, edge = edge }
    roundIcons[icon] = e
  end
  corners = corners or T.Corners()
  e.plain = plain
  local want = corners ~= "square" and not plain
  if e.on ~= want and pcall(want and icon.AddMaskTexture or icon.RemoveMaskTexture, icon, e.mask) then e.on = want end
end
-- A small picture, sharp (user 2026-12-25: "clean up these icons they are a bit blurry/ pixelated"). The client has no smaller versions of a
-- .tga, and the game's ! and ? are 32 pixels: squeezed or enlarged they break up. So the file drawn for as many pixels as the picture has on the
-- screen is taken (tools/draw_small.py), again when the scale changes. The game's own icons have their smaller versions.
-- size: its height in the frame's units (else its own). crop: a step's picture - an item's icon loses its worn edge, a sign is shown whole
local GOSSIP = "Interface\\GossipFrame\\"
T.SIGN = { [GOSSIP .. "AvailableQuestIcon"] = "s_accept", [GOSSIP .. "ActiveQuestIcon"] = "s_turnin" }
local SMALL = { s_accept = { 16, 32, 64 }, s_turnin = { 16, 32, 64 }, i_dungeon = { 16, 32, 64 }, i_clean = { 32, 64 }, i_close = { 32, 64 },
  i_questicus = { 32, 64 }, p_portal = { 32, 64 }, p_farm = { 32, 64 }, pin = { 32, 64 }, pin_ring = { 32, 64 } }
local pics = setmetatable({}, { __mode = "k" })
-- the file for that many pixels: the next bigger one (a hair of enlarging can't be seen), the big one past the last
local function sizesOf(path)
  if type(path) ~= "string" then return nil end
  local name = T.SIGN[path] or (path:sub(1, #Q.MEDIA) == Q.MEDIA and path:sub(#Q.MEDIA + 1)) or nil
  return name and SMALL[name], name
end
function T.PicFile(path, px)
  local sizes, name = sizesOf(path)
  if not sizes then return path end
  -- (the 16 is drawn on whole pixels: right only when it's shown at 16, squeezed to 14 it is softer than the 32)
  for _, n in ipairs(sizes) do if px <= n * 1.04 and (n > 16 or px >= 15.4) then return Q.MEDIA .. name .. "_" .. n end end
  return T.SIGN[path] and Q.MEDIA .. name .. "_" .. sizes[#sizes] or path
end
local function dress(t, e)
  local path = e.path
  -- (the game's own pictures always plainly, never with a filter of their own: SetTexture(icon, nil, nil, "TRILINEAR") crashed the game while it
  -- read the icon's file - user 2026-12-25, #366, twice at login on the pocket watch; CC Messenger and ForeverLevelingBiS had the same)
  if not sizesOf(path) then t:SetTexture(path) return end
  local size = e.size or t.GetHeight and t:GetHeight()
  if type(size) ~= "number" or Q.Secret(size) or size <= 0 then size = 16 end
  -- (a file that came with an update isn't there until the game is started again: the old picture until then)
  if t:SetTexture(T.PicFile(path, size / pixel(t.GetParent and t:GetParent()))) == false and t:SetTexture(path) == false and path == Q.MEDIA .. "pin" then t:SetTexture(Q.MEDIA .. "dot") end
end
function T.Pic(t, path, size, crop)
  local e = pics[t]
  if not e then e = {}; pics[t] = e end
  e.path, e.size = path, size
  if crop then
    local icon = type(path) == "number" or type(path) == "string" and path:lower():find("^interface\\icons\\") ~= nil
    T.RoundIcon(t, nil, not icon)
    if icon then T.IconCoord(t, 0.08, 0.92, 0.08, 0.92) else T.IconCoord(t, 0, 1, 0, 1) end
  end
  dress(t, e)
end
function T.PicsAgain() for t, e in pairs(pics) do if sizesOf(e.path) then pcall(dress, t, e) end end end
-- the same in the middle of a line of text
function T.PicText(path, size)
  return ("|T%s:%d|t"):format(T.PicFile(path, size / pixel(UIParent)), size)
end
-- one menu at a time: the one that opens closes the other at once (user 2026-12-26: "Mode button and menu button can open at the same time and
-- cause a visual glitch while overlapping")
local menus = {}
function T.OneMenu(f)
  if not f then return end
  menus[#menus + 1] = f
  local function alone() for _, o in ipairs(menus) do if o ~= f and o:IsShown() then o:Hide() end end end
  f:HookScript("OnShow", alone)
  -- (just made, for its first opening: it is shown already, the game says nothing)
  alone()
end
function T.SetBorderColor(f, r, g, b, a)
  for _, l in ipairs(f.__border or {}) do l:SetVertexColor(r, g, b, a or 1) end
end

-- Text on Questicus' own labels goes through the language pack: a label set to an English phrase
-- (or lines of them) shows the translation. Text put together from pieces is translated by the caller.
-- how strong a plain border is (Options, Look, Borders: none at all)
function T.EdgeAlpha(a) return T.c.line[4] == 0 and 0 or a end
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

-- a saved place is { point, x, y } on the screen. An empty or broken one (the client gave none: user 2026-12-26) = the middle
local POINT = { TOPLEFT = 1, TOP = 1, TOPRIGHT = 1, LEFT = 1, CENTER = 1, RIGHT = 1, BOTTOMLEFT = 1, BOTTOM = 1, BOTTOMRIGHT = 1 }
local function place(p, x, y)
  if Q.Secret(p) or Q.Secret(x) or Q.Secret(y) or not (p and POINT[p]) or type(x) ~= "number" or type(y) ~= "number" or x ~= x or y ~= y then return nil end
  return { p, x, y }
end
function T.GoodPlace(at) return type(at) == "table" and place(at[1], at[2], at[3]) or nil end
function T.PlaceAt(f, at)
  at = T.GoodPlace(at)
  f:ClearAllPoints()
  if at then f:SetPoint(at[1], UIParent, at[1], at[2], at[3]) else f:SetPoint("CENTER", UIParent, "CENTER", 0, 0) end
end
function T.PlaceOf(f)
  local p, _, _, x, y = f:GetPoint()
  return place(p, x, y)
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
  slices(outer, 1, "BORDER", 6, 9, 0):SetVertexColor(0, 0, 0, 1)
  f.outer = outer
  local bar = CreateFrame("Frame", nil, f)
  bar:SetPoint("TOPLEFT"); bar:SetPoint("TOPRIGHT"); bar:SetHeight(24)
  -- header band: rounded top row + gradient body
  local h1, h2 = T.c.head1 or T.c.bg2, T.c.head2 or T.c.bg
  local cap = slices(bar, "fill", "ARTWORK", 0, 6, 2)
  -- (only its top row: under it the band's own surface)
  function cap:Uses(k) return self.n > 0 and (k == "T" or k == "TL" or k == "TR") end
  cap:SetShown(true)
  for _, k in ipairs({ "TL", "T", "TR" }) do cap.p[k]:SetVertexColor(h1[1], h1[2], h1[3], 1) end
  local bt = bar:CreateTexture(nil, "ARTWORK")
  bt:SetTexture(WHITE); bt:SetVertexColor(rgba(T.c.bg2))
  bt:SetPoint("BOTTOMRIGHT", -2, 0)
  local lay = cap.Layout
  function cap:Layout() lay(self); bt:SetPoint("TOPLEFT", 2, -2 - (self.rr or 0)) end
  cap:Layout()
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
      local at = T.PlaceOf(f)
      -- (the client lost its place: back to the last one, never nowhere)
      if at then store.at = at else T.PlaceAt(f, store.at) end
    end
  end)
  local close = CreateFrame("Button", nil, bar)
  close:SetSize(20, 20)
  close.icon = close:CreateTexture(nil, "ARTWORK")
  close.icon:SetSize(12, 12); close.icon:SetPoint("CENTER")
  T.Pic(close.icon, Q.MEDIA .. "i_close", 12); close.icon:SetVertexColor(rgba(T.c.dim))
  close:SetPoint("RIGHT", -5, 0)
  close:SetScript("OnEnter", function(s) s.icon:SetVertexColor(rgba(T.c.gold)) end)
  close:SetScript("OnLeave", function(s) s.icon:SetVertexColor(rgba(T.c.dim)) end)
  close:SetScript("OnClick", function() f:Hide() end)
  f.close = close
  T.PlaceAt(f, store and store.at)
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
    T.SetBorderColor(s, T.c.line[1], T.c.line[2], T.c.line[3], T.EdgeAlpha(1))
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
  T.Glow(b, 0.15, 3)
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
      T.SetBorderColor(self, T.c.line[1], T.c.line[2], T.c.line[3], T.EdgeAlpha(1))
      self.bg:SetVertexColor(rgba(T.c.bg2))
    end
  end
  b:SetScript("OnEnter", function(s) if not s.selected then T.SetBorderColor(s, T.c.text[1], T.c.text[2], T.c.text[3], 0.8) end end)
  b:SetScript("OnLeave", function(s) s:SetSelected(s.selected) end)
  return b
end

-- ------------------------------------------------------------------ scroll bars (user 2026-12-25: "Make all scroll bars click and draggable to
-- scroll all windows that have a scroll feature"): one kind for every window. Drag its thumb; a click beside it takes the thumb there; the
-- mouse wheel over it does what it does over the list. o = { get = function() return position, how much more there is than fits, how much
-- fits end, set = function(position) end, wheel = function(delta) end, step = only whole steps, flat = lies under its list,
-- area = the frame it stands beside (x = its middle, from the area's right edge; top / bottom = kept free; parent, when it isn't the
-- area; level = above the area's), or none: whoever draws it gives it its place and size. least = shorter than this: not shown }
T.BAR = 10                              -- (how wide it is to the mouse; what you see is 3, under the mouse 5)
local function along(b)
  local cx, cy = GetCursorPosition()
  local s = b:GetEffectiveScale()
  local from = b.o.flat and b:GetLeft() or not b.o.flat and b:GetTop()
  if type(cx) ~= "number" or type(from) ~= "number" or type(s) ~= "number" or s <= 0 then return nil end
  if b.o.flat then return cx / s - from end
  return from - cy / s
end
local function barColor(b)
  local a, hot = T.c.accent, b.grab or b.over
  b.thumb:SetVertexColor(a[1], a[2], a[3], hot and 1 or 0.6)
  b.track:SetVertexColor(1, 1, 1, hot and 0.14 or 0.07)
  if b.o.flat then b.thumb:SetHeight(hot and 5 or 3) else b.thumb:SetWidth(hot and 5 or 3) end
end
local function letGo(b)
  b.grab = false
  b:SetScript("OnUpdate", nil)
  barColor(b)
end
local function dragTo(b)
  if not b.grab then return end
  if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then letGo(b) return end
  local p, o = along(b), b.o
  local way = (b.len or 0) - (b.size or 0)
  if not p or way <= 0 then return end
  local v = math.max(0, math.min(1, (p - b.grab) / way)) * b.room
  if o.step then v = math.min(b.room, math.floor(v / o.step + 0.5) * o.step) end
  if math.abs(v - (b.pos or 0)) > 0.01 then o.set(v); b:Update() end
end
local function barUpdate(b)
  local o = b.o
  local pos, room, view = o.get()
  local len = o.flat and b:GetWidth() or not o.flat and b:GetHeight()
  if o.area then
    len = (o.area:GetHeight() or 0) - (o.top or 0) - (o.bottom or 0)
    if not o.area:IsShown() then len = 0 end
  end
  if type(len) ~= "number" or not room or room < 1 or not view or view <= 0 or len < (o.least or 24) then
    if b.grab then letGo(b) end
    b:Hide()
    return
  end
  b.pos, b.room, b.len = math.max(0, math.min(room, pos or 0)), room, len
  b.size = math.min(len * 0.9, math.max(20, len * view / (view + room)))
  local at = (len - b.size) * b.pos / room
  b.thumb:ClearAllPoints()
  if o.flat then b.thumb:SetPoint("LEFT", at, 0); b.thumb:SetWidth(b.size)
  else b.thumb:SetPoint("TOP", 0, -at); b.thumb:SetHeight(b.size) end
  b.at = at
  if o.area then b:SetFrameLevel((o.area:GetFrameLevel() or 1) + (o.level or 12)) end
  barColor(b)
  b:Show()
end
function T.ScrollBar(parent, o)
  local b = CreateFrame("Frame", nil, parent)
  b.o = o
  b.grab, b.over, b.size = false, false, false
  b:EnableMouse(true)
  b:EnableMouseWheel(true)
  b.track = b:CreateTexture(nil, "BACKGROUND"); b.track:SetTexture(WHITE)
  b.thumb = b:CreateTexture(nil, "ARTWORK"); b.thumb:SetTexture(WHITE)
  if o.flat then b.track:SetHeight(3); b.track:SetPoint("LEFT"); b.track:SetPoint("RIGHT")
  else b.track:SetWidth(3); b.track:SetPoint("TOP"); b.track:SetPoint("BOTTOM") end
  b.Update, b.Drag = barUpdate, dragTo
  b:SetScript("OnMouseDown", function(s, btn)
    if btn ~= "LeftButton" or not s.size then return end
    local p = along(s)
    if not p then return end
    -- (beside the thumb: it comes to the mouse, and goes on with it)
    s.grab = p >= s.at and p <= s.at + s.size and p - s.at or s.size / 2
    s:SetScript("OnUpdate", dragTo)
    dragTo(s)
    barColor(s)
  end)
  b:SetScript("OnMouseUp", function(s, btn) if btn == "LeftButton" then letGo(s) end end)
  b:SetScript("OnHide", function(s) s.over = false; letGo(s) end)
  b:SetScript("OnEnter", function(s) s.over = true; barColor(s) end)
  b:SetScript("OnLeave", function(s) s.over = false; barColor(s) end)
  b:SetScript("OnMouseWheel", function(s, d) if s.o.wheel then s.o.wheel(d) end end)
  if o.area then
    local x = (o.x or 0) - T.BAR / 2
    b:SetWidth(T.BAR)
    b:SetPoint("TOPLEFT", o.area, "TOPRIGHT", x, -(o.top or 0))
    b:SetPoint("BOTTOMLEFT", o.area, "BOTTOMRIGHT", x, o.bottom or 0)
    if parent ~= o.area then
      o.area:HookScript("OnHide", function() b:Hide() end)
      o.area:HookScript("OnShow", function() b:Update() end)
    end
    b:Hide()
  end
  return b
end
-- a plain scroll window: the wheel (step = how far one notch goes) and a bar beside it (x = as above), which follows by itself
function T.Scrolls(sf, child, step, x)
  local function room() return math.max(0, (child:GetHeight() or 0) - (sf:GetHeight() or 0)) end
  function sf:ScrollTo(v) self:SetVerticalScroll(math.max(0, math.min(room(), v))); self.bar:Update() end
  local function wheel(d) sf:ScrollTo((sf:GetVerticalScroll() or 0) - d * step) end
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function(_, d) wheel(d) end)
  -- (the window's, not the scroll frame's: one that clips its children would cut it off)
  sf.bar = T.ScrollBar(sf:GetParent() or sf, { area = sf, x = x or 3, wheel = wheel, set = function(v) sf:ScrollTo(v) end,
    get = function() return sf:GetVerticalScroll() or 0, room(), sf:GetHeight() or 0 end })
  local function follow() sf.bar:Update() end
  sf:HookScript("OnVerticalScroll", follow)
  sf:HookScript("OnShow", follow)
  -- (the list got shorter: never left scrolled past its end)
  local function fit()
    if (sf:GetHeight() or 0) > 1 and (sf:GetVerticalScroll() or 0) > room() then sf:SetVerticalScroll(room()) end
    follow()
  end
  sf:HookScript("OnSizeChanged", fit)
  child:HookScript("OnSizeChanged", fit)
  return sf.bar
end
-- a list of a fixed number of lines that keeps list.offset and list.count itself (Questicus Maps' pins and notes)
function T.ListBar(list, rows, x, top, high, refresh)
  list.bar = T.ScrollBar(list, { area = list, x = x, top = top, step = 1, level = 6,
    bottom = 0, get = function() return list.offset or 0, math.max(0, (list.count or 0) - rows), rows end,
    set = function(v) list.offset = v; refresh() end, wheel = function(d) list.offset = (list.offset or 0) - d * 3; refresh() end })
  local b = list.bar
  b.o.bottom = math.max(0, (list:GetHeight() or 0) - top - high)
  b:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", x - T.BAR / 2, b.o.bottom)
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
  T.RFill(box, { 0, 0, 0, 1 }, 4)
  b.color = T.RFill(box, { 1, 1, 1, 1 }, 3, "ARTWORK", 0, 2)
  T.Border(box, T.c.line, 4)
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
  local part = CreateFrame("Frame", nil, f)
  part:EnableMouse(false)
  -- (follows the look: theme, your colours, Ellesmere mode; drawn on the bar itself, so words on the bar stay on top)
  f.fill = slices(part, "fill", "ARTWORK", 0, math.max(1, math.floor(h / 2)), 0, f)
  f.fill:SetVertexColor(rgba(T.c.accent))
  skin(f.fill, T.c.accent)
  part:SetPoint("TOPLEFT"); part:SetPoint("BOTTOMLEFT")
  function f:SetValue(p)
    p = math.max(0, math.min(1, p or 0))
    part:SetWidth(math.max(0.001, (self:GetWidth() or w) * p))
    self.fill:SetShown(p > 0)
  end
  f:SetValue(0)
  return f
end

-- Command Center is loaded before Questicus (OptionalDeps): use its colours from the start
T.ApplyCommandCenter()
