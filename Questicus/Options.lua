-- Questicus options window (/qc options) and a button in the game's AddOns settings.
local Q = Questicus
local T = Q.T
local L = Q.L
local frame

-- The window: a list of sections on the left, one short page on the right. Each page groups the
-- settings by what they're for, with a line saying what the page is about.
local W, H, SIDE = 640, 520, 150

local function sizeRow(parent, text, get, set)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(440, 26)
  local l = T.Text(f, 12)
  l:SetPoint("LEFT")
  l:SetText(L[text])
  local seg = T.Segments(f, { { 0.8, "Small" }, { 1, "Normal" }, { 1.25, "Large" } }, get,
    function(v) set(v); Q:Send("QC_SETTINGS") end, 72)     -- (the map / minimap redraw at the new size)
  seg:SetPoint("LEFT", 170, 0)
  f.Refresh = seg.Refresh
  return f
end

-- ------------------------------------------------------------------ search box
-- A box over the list of sections: type a word and the settings that match come up underneath
-- (their name, then page > group). Click one, or Enter for the first: its page opens, scrolled to
-- it, and it lights up for a moment. Up / Down pick in the list, Esc clears the box.
local OS = {}
Q.OptionsSearch = OS
local MAXROWS = 8

local function words(q)
  local w = {}
  for part in q:lower():gmatch("%S+") do w[#w + 1] = part end
  return w
end

-- index: { {pi, y, t = label, tip, g = group, page = true for a page itself}, ... }; pageNames[pi]
function OS.Match(index, pageNames, q)
  q = (q or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if q == "" then return {} end
  local lq, ws = q:lower(), words(q)
  local found, seen = {}, {}
  for n, e in ipairs(index) do
    local t = (e.t or ""):lower()
    local rest = ((e.tip or "") .. " " .. (e.g or "") .. " " .. (pageNames[e.pi] or "")):lower()
    local score, ok = 0, true
    for _, w in ipairs(ws) do
      if t:find(w, 1, true) then
        score = score + 10
        if t:sub(1, #w) == w or t:find(" " .. w, 1, true) then score = score + 4 end
      elseif rest:find(w, 1, true) then
        score = score + 2
      else
        ok = false
        break
      end
    end
    local key = e.pi .. ":" .. e.y .. ":" .. t
    if ok and not seen[key] then
      seen[key] = true
      if t:sub(1, #lq) == lq then score = score + 60
      elseif t:find(lq, 1, true) then score = score + 30 end
      if e.page then score = score + 6 end
      found[#found + 1] = { e = e, s = score - #t / 100, n = n }
    end
  end
  table.sort(found, function(a, b) if a.s ~= b.s then return a.s > b.s end return a.n < b.n end)
  local out = {}
  for i = 1, #found do out[i] = found[i].e end
  return out
end

function OS.Attach(frame, side, index, pages, show)
  local pageNames = {}
  for _, e in ipairs(index) do if e.page then pageNames[e.pi] = e.t end end

  local box = CreateFrame("EditBox", nil, side)
  box:SetHeight(24)
  box:SetPoint("TOPLEFT", 6, -6)
  box:SetPoint("TOPRIGHT", -6, -6)
  box:SetAutoFocus(false)
  box:SetFont(T.FONT, 12, "")
  box:SetTextColor(0.95, 0.92, 0.85)
  box:SetTextInsets(22, 20, 0, 0)
  box:SetMaxLetters(40)
  T.RFill(box, { T.c.bg[1] * 0.6, T.c.bg[2] * 0.6, T.c.bg[3] * 0.6, 1 }, 5)
  T.Border(box, T.c.line, 5)
  local glass = box:CreateTexture(nil, "OVERLAY")
  glass:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
  glass:SetSize(14, 14)
  glass:SetPoint("LEFT", 6, -1)
  glass:SetVertexColor(0.75, 0.75, 0.75)
  local hint = T.Text(box, 11, T.c.dim)
  hint:SetPoint("LEFT", 22, 0)
  hint:SetPoint("RIGHT", -20, 0)
  hint:SetWordWrap(false)
  hint:SetText(L["Search settings"])
  local clear = CreateFrame("Button", nil, box)
  clear:SetSize(16, 16)
  clear:SetPoint("RIGHT", -4, 0)
  clear.x = T.Text(clear, 12, T.c.dim)
  clear.x:SetPoint("CENTER")
  clear.x:SetText("x")
  clear:Hide()

  -- the list of suggestions under the box (wider than the side panel, over the page)
  local list = CreateFrame("Frame", nil, frame)
  list:SetFrameStrata("FULLSCREEN_DIALOG")
  list:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -2)
  list:SetWidth(330)
  T.RFill(list, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.98 }, 6)
  T.Border(list, T.c.line, 6)
  list:EnableMouse(true)
  list:Hide()
  local rows, results, sel = {}, {}, 1
  local none = T.Text(list, 11, T.c.dim)
  none:SetPoint("TOPLEFT", 10, -8)
  none:SetText(L["No settings match"])

  local flash = CreateFrame("Frame", nil, frame)
  flash:Hide()
  local glow
  local function light(pg, y)
    if not glow then
      glow = pg:CreateTexture(nil, "BACKGROUND")
      glow:SetColorTexture(T.c.accent[1], T.c.accent[2], T.c.accent[3], 1)
    end
    glow:SetParent(pg)
    glow:ClearAllPoints()
    glow:SetPoint("TOPLEFT", pg, "TOPLEFT", 0, y + 2)
    glow:SetSize(pg:GetWidth() - 4, 26)
    glow:Show()
    flash.t = 0
    flash:Show()
  end
  flash:SetScript("OnUpdate", function(self, el)
    self.t = self.t + el
    local a = self.t < 0.3 and 0.35 or math.max(0, 0.35 * (1 - (self.t - 0.3) / 1.3))
    if glow then glow:SetAlpha(a) end
    if self.t > 1.6 then self:Hide(); if glow then glow:Hide() end end
  end)

  local function go(e)
    if not e then return end
    list:Hide()
    box:ClearFocus()
    show(e.pi)
    local pg = pages[e.pi]
    if pg and pg.ScrollTo then pg.ScrollTo(e.page and 0 or (-e.y - 40)) end
    if pg and not e.page then light(pg, e.y) end
  end

  local function paint()
    for i, r in ipairs(rows) do r.sel:SetShown(i == sel and r:IsShown()) end
  end
  local function update()
    local text = box:GetText() or ""
    hint:SetShown(text == "" and not box:HasFocus())
    clear:SetShown(text ~= "")
    if text:gsub("%s", "") == "" then list:Hide(); return end
    results = OS.Match(index, pageNames, text)
    sel = 1
    local n = math.min(MAXROWS, #results)
    for i = 1, n do
      local r = rows[i]
      if not r then
        r = CreateFrame("Button", nil, list)
        r:SetSize(318, 34)
        r:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 36)
        r.sel = T.RFill(r, { T.c.accent[1] * 0.35, T.c.accent[2] * 0.35, T.c.accent[3] * 0.35, 1 }, 5)
        r.name = T.Text(r, 12)
        r.name:SetPoint("TOPLEFT", 8, -4)
        r.name:SetPoint("RIGHT", -6, 0)
        r.name:SetWordWrap(false)
        r.path = T.Text(r, 10, T.c.dim)
        r.path:SetPoint("TOPLEFT", 8, -19)
        r.path:SetPoint("RIGHT", -6, 0)
        r.path:SetWordWrap(false)
        r:SetScript("OnClick", function(s) go(s.e) end)
        r:SetScript("OnEnter", function(s) sel = s.i; paint() end)
        rows[i] = r
      end
      local e = results[i]
      r.e, r.i = e, i
      r.name:SetText(e.t)
      local where = pageNames[e.pi] or ""
      if e.page then where = e.tip or where
      elseif e.g and e.g ~= e.t then where = where .. "  >  " .. e.g end
      r.path:SetText(where)
      r:Show()
    end
    for i = n + 1, #rows do rows[i]:Hide() end
    none:SetShown(n == 0)
    list:SetHeight(n == 0 and 30 or (n * 36 + 10))
    list:Show()
    paint()
  end

  box:SetScript("OnTextChanged", update)
  box:SetScript("OnEditFocusGained", function() hint:Hide(); if (box:GetText() or "") ~= "" then update() end end)
  box:SetScript("OnEditFocusLost", function() hint:SetShown((box:GetText() or "") == "") end)
  box:SetScript("OnEnterPressed", function() go(list:IsShown() and results[sel]) end)
  box:SetScript("OnEscapePressed", function()
    if (box:GetText() or "") ~= "" then box:SetText("") else box:ClearFocus() end
  end)
  box:SetScript("OnTabPressed", function()
    local n = math.min(MAXROWS, #results)
    if n > 0 then sel = sel % n + 1; paint() end
  end)
  box:SetScript("OnKeyDown", function(_, key)
    local n = math.min(MAXROWS, #results)
    if n == 0 then return end
    if key == "DOWN" then sel = sel % n + 1; paint()
    elseif key == "UP" then sel = (sel - 2) % n + 1; paint() end
  end)
  clear:SetScript("OnClick", function() box:SetText(""); box:ClearFocus() end)
  frame:HookScript("OnHide", function() list:Hide() end)
  frame.HideSearchList = function() list:Hide() end
  frame.search = box
  function frame.Search(text)
    box:SetText(text or "")
    box:SetFocus()
    box:SetCursorPosition(#(text or ""))
  end
end

local function build()
  frame = T.Window("QuesticusOptions", W, H, "Questicus options", nil)
  frame:SetFrameStrata("DIALOG")
  local db, pr = Q.db, function() return Q.prefs end
  local refresh = {}
  local pages, tabs = {}, {}
  -- everything on every page, for the search box (label, its tip, page and group, where it sits)
  local index = {}
  local function idx(pg, text, tip, y)
    if type(text) ~= "string" or text == "" then return end
    index[#index + 1] = { pi = pg.pi, y = y or pg.y, t = L[text], tip = type(tip) == "string" and L[tip] or nil, g = type(pg.grp) == "string" and pg.grp or nil }
  end
  local TABTOP = -40

  -- left: the sections
  local side = CreateFrame("Frame", nil, frame)
  side:SetPoint("TOPLEFT", 10, -34)
  side:SetPoint("BOTTOMLEFT", 10, 40)
  side:SetWidth(SIDE)
  T.RFill(side, T.c.bg2, 6)

  local function show(i)
    for k, pg in ipairs(pages) do pg.sf:SetShown(k == i) end
    for k, t in ipairs(tabs) do
      local on = k == i
      t.sel:SetShown(on)
      t.label:SetTextColor(on and 1 or 0.8, on and 0.85 or 0.8, on and 0.35 or 0.82)
    end
    frame.page = i
    if frame.HideSearchList then frame.HideSearchList() end
  end

  -- one page: title, one line about it, then settings added top to bottom
  local function page(title, about)
    local i = #pages + 1
    -- (a page taller than the window scrolls with the mouse wheel: nothing runs off the bottom)
    local sf = CreateFrame("ScrollFrame", nil, frame)
    sf:SetPoint("TOPLEFT", side, "TOPRIGHT", 16, 0)
    sf:SetPoint("BOTTOMRIGHT", -16, 40)
    sf:Hide()
    local pg = CreateFrame("Frame", nil, sf)
    pg:SetSize(W - SIDE - 52, 10)
    sf:SetScrollChild(pg)
    pg.sf = sf
    local thumb = sf:CreateTexture(nil, "OVERLAY")
    thumb:SetColorTexture(1, 1, 1, 0.25)
    thumb:SetWidth(3)
    thumb:Hide()
    local function scrollTo(v)
      local max = math.max(0, (pg:GetHeight() or 0) - (sf:GetHeight() or 0))
      v = math.max(0, math.min(max, v))
      sf:SetVerticalScroll(v)
      local vh = sf:GetHeight() or 1
      if max > 1 and vh > 1 then
        local th = math.max(20, vh * vh / (pg:GetHeight() or vh))
        thumb:SetHeight(th)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOPRIGHT", sf, "TOPRIGHT", 10, -(vh - th) * v / max)
        thumb:Show()
      else
        thumb:Hide()
      end
    end
    pg.ScrollTo = scrollTo
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(_, d) scrollTo((sf:GetVerticalScroll() or 0) - d * 40) end)
    sf:SetScript("OnShow", function() scrollTo(sf:GetVerticalScroll() or 0) end)
    local h = T.Text(pg, 15, T.c.gold)
    h:SetPoint("TOPLEFT", 0, -4)
    h:SetText(L[title])
    local a = T.Text(pg, 11, T.c.dim)
    a:SetPoint("TOPLEFT", 0, -26)
    a:SetPoint("RIGHT", 0, 0)
    a:SetJustifyH("LEFT")
    a:SetText(L[about])
    pg.y = -56
    pg.pi = i
    pages[i] = pg
    index[#index + 1] = { pi = i, y = 0, t = L[title], tip = L[about], page = true }
    local t = CreateFrame("Button", nil, side)
    t:SetSize(SIDE - 8, 26)
    t:SetPoint("TOPLEFT", 4, TABTOP - (i - 1) * 30)
    t.sel = T.RFill(t, { T.c.accent[1] * 0.35, T.c.accent[2] * 0.35, T.c.accent[3] * 0.35, 1 }, 5)
    t.label = T.Text(t, 12)
    t.label:SetPoint("LEFT", 10, 0)
    t.label:SetText(L[title])
    t.key = title
    t:SetScript("OnClick", function() show(i) end)
    tabs[i] = t
    return pg
  end
  local function group(pg, text)
    pg.y = pg.y - 6
    pg.grp = L[text]
    idx(pg, text)
    local g = T.Text(pg, 12, T.c.gold)
    g:SetPoint("TOPLEFT", 0, pg.y)
    g:SetText(L[text])
    pg.y = pg.y - 20
  end
  local function check(pg, text, get, set, tip)
    idx(pg, text, tip)
    local b = T.Check(pg, text, get, function(v) set(v); Q:Send("QC_OPTION"); Q:Send("QC_SETTINGS") end, tip)
    b:SetPoint("TOPLEFT", 8, pg.y)
    b:SetWidth(440)
    refresh[#refresh + 1] = function() b:Refresh() end
    pg.y = pg.y - 23
    return b
  end
  local function size(pg, text, get, set)
    idx(pg, text)
    local r = sizeRow(pg, text, get, set)
    r:SetPoint("TOPLEFT", 8, pg.y)
    refresh[#refresh + 1] = r.Refresh
    pg.y = pg.y - 30
  end
  local function buttons(pg, list)
    pg.y = pg.y - 6
    local x = 8
    for _, b in ipairs(list) do
      idx(pg, b[1], b[4])
      local btn = T.Button(pg, b[1], b[2], 24)
      btn:SetPoint("TOPLEFT", x, pg.y)
      btn.tip = b[4]
      btn:SetScript("OnClick", b[3])
      x = x + b[2] + 8
    end
    pg.y = pg.y - 32
  end

  local function choice(pg, text, opts, get, set, w, x)
    local words = {}
    for _, o in ipairs(opts) do
      if type(o[2]) == "string" then words[#words + 1] = L[o[2]] end
      if type(o[3]) == "string" then words[#words + 1] = L[o[3]] end
    end
    idx(pg, text, table.concat(words, " "))
    local f = CreateFrame("Frame", nil, pg)
    f:SetSize(440, 26)
    f:SetPoint("TOPLEFT", 8, pg.y)
    local l = T.Text(f, 12)
    l:SetPoint("LEFT")
    l:SetText(L[text])
    local seg = T.Segments(f, opts, get, function(v) set(v); Q:Send("QC_OPTION"); Q:Send("QC_SETTINGS") end, w or 64)
    seg:SetPoint("LEFT", x or 130, 0)
    refresh[#refresh + 1] = seg.Refresh
    pg.y = pg.y - 30
  end
  local function slider(pg, text, lo, hi, step, get, set, fmt)
    idx(pg, text)
    local f = CreateFrame("Frame", nil, pg)
    f:SetSize(440, 26)
    f:SetPoint("TOPLEFT", 8, pg.y)
    local l = T.Text(f, 12)
    l:SetPoint("LEFT")
    l:SetText(L[text])
    local sl = T.Slider(f, lo, hi, step, get, set, fmt, 200)
    sl:SetPoint("LEFT", 130, 0)
    refresh[#refresh + 1] = sl.Refresh
    pg.y = pg.y - 30
  end
  -- pictures to choose from, three in a row: opts = { { value, name, tip, paint(card) }, ... }
  local function cards(pg, opts, get, set, h)
    local cw = 138
    local list = {}
    local function mark() for i, b in ipairs(list) do b.rn = 0; opts[i][4](b); b:SetSelected(get() == b.value) end end
    for i, o in ipairs(opts) do
      idx(pg, o[2], o[3], pg.y - math.floor((i - 1) / 3) * (h + 6))
      local b = CreateFrame("Button", nil, pg)
      b:SetSize(cw, h)
      b:SetPoint("TOPLEFT", 8 + ((i - 1) % 3) * (cw + 6), pg.y - math.floor((i - 1) / 3) * (h + 6))
      b.value, b.rects, b.rn = o[1], {}, 0
      b.bg = T.RFill(b, { 0, 0, 0, 1 })
      b.edge = T.Border(b, { 0, 0, 0, 1 })
      b.label = T.Text(b, 12, T.c.text)
      b.label:SetPoint("BOTTOMLEFT", 8, 6); b.label:SetPoint("BOTTOMRIGHT", -4, 6)
      b.label:SetWordWrap(false)
      b.label:SetText(L[o[2]])
      function b:SetSelected(on)
        self.on = on
        local a, f, l = T.c.accent, T.c.bg2, T.c.line
        self.bg:SetVertexColor(f[1] + (on and a[1] * 0.14 or 0), f[2] + (on and a[2] * 0.12 or 0), f[3] + (on and a[3] * 0.1 or 0), 1)
        self.edge:SetVertexColor(on and a[1] or l[1], on and a[2] or l[2], on and a[3] or l[3], 1)
      end
      b:SetScript("OnEnter", function(s)
        s.edge:SetVertexColor(T.c.text[1], T.c.text[2], T.c.text[3], 0.8)
        if o[3] then GameTooltip:SetOwner(s, "ANCHOR_TOP"); GameTooltip:SetText(L[o[3]], 1, 1, 1, 1, true); GameTooltip:Show() end
      end)
      b:SetScript("OnLeave", function(s) GameTooltip:Hide(); s:SetSelected(s.on) end)
      b:SetScript("OnClick", function() set(o[1]); mark(); Q:Send("QC_OPTION"); Q:Send("QC_SETTINGS") end)
      list[i] = b
    end
    refresh[#refresh + 1] = mark
    mark()
    pg.y = pg.y - math.ceil(#opts / 3) * (h + 6) - 4
  end
  -- a little window drawn on a card: rect(x, y, w, h, colour)
  local function rect(b, x, y, w, h, c, a)
    -- (painted again with every look: the same pieces)
    b.rn = b.rn + 1
    local t = b.rects[b.rn] or b:CreateTexture(nil, "ARTWORK")
    b.rects[b.rn] = t
    t:SetTexture("Interface\\Buttons\\WHITE8x8")
    t:SetVertexColor(c[1], c[2], c[3], a or 1)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", x, -y); t:SetSize(w, h)
    return t
  end
  local function note(pg, text, lines)
    local n = T.Text(pg, 11, T.c.dim)
    n:SetPoint("TOPLEFT", 8, pg.y)
    n:SetWidth(440)
    n:SetJustifyH("LEFT")
    n:SetText(L[text])
    pg.y = pg.y - (lines or 1) * 14 - 6
  end
  local look = T.Look
  local function applyLook() T.Apply(); for _, f in ipairs(refresh) do f() end end

  -- 1. General
  local p = page("General", "The guide window, the arrow and where to start over.")
  group(p, "Guide window")
  check(p, "Show the guide window", function() return db.guide.shown end, function(v)
    if v then Q:ShowGuide() else Q:HideGuide() end
  end)
  check(p, "Lock it in place", function() return db.guide.locked end, function(v) db.guide.locked = v end)
  check(p, "Show icons at the top", Q.Guide.IconsOn, function(v) db.guide.icons = v; Q.Guide:Refresh() end,
    "The Menu button next to the name has all of it too.")
  for _, e in ipairs(Q.Guide.ICONS) do
    check(p, L("Icon: %s", L[e[2]]), function() return not (type(db.guide.iconOff) == "table" and db.guide.iconOff[e[1]]) end, function(v)
      db.guide.iconOff = type(db.guide.iconOff) == "table" and db.guide.iconOff or {}
      db.guide.iconOff[e[1]] = not v or nil
      Q.Guide:Refresh()
    end)
  end
  slider(p, "Size", 0.6, 1.8, 0.05, function() return db.guide.scale or 1 end, function(v)
    db.guide.scale = v
    local f = Q.Guide.Frame()
    if f then f:SetScale(v) end
    Q.Tuck.Soon()
  end)
  -- tucked away instead of closed (Tuck.lua)
  local TK = Q.Tuck
  group(p, "Tuck the guide away")
  note(p, "The - at the top of the guide makes it small; a click on that brings it back.", 1)
  local styles = {}
  for i, s in ipairs(TK.STYLES) do styles[i] = { s[1], s[2], s[3] } end
  choice(p, "Into", styles, TK.Picked, TK.SetStyle, 84, 88)
  choice(p, "In a dungeon", { { "mini", "Mini tracker" }, { "round", "Round button" } }, TK.RunPicked, TK.SetRun, 126, 90)
  choice(p, "Mini tracker", { { "h", "Horizontal" }, { "v", "Vertical" } }, function() return TK.RunTurned() and "v" or "h" end, function(v) TK.Turn(v == "v") end, 126, 90)
  choice(p, "The x", { { "tuck", "Tucks it away" }, { "close", "Closes it" } }, function() return TK.XTucks() and "tuck" or "close" end,
    function(v) TK.Cfg().x = v end, 126, 90)
  do
    idx(p, "Key", L["Tuck the guide away / bring it back"])
    local f = CreateFrame("Frame", nil, p)
    f:SetSize(440, 26); f:SetPoint("TOPLEFT", 8, p.y)
    local l = T.Text(f, 12); l:SetPoint("LEFT"); l:SetText(L["Key"])
    local b = T.Button(f, "Set key", 126, 24); b:SetPoint("LEFT", 90, 0)
    b.tip, b.catching = "Tuck the guide away / bring it back", false
    local say = T.Text(f, 11, T.c.dim); say:SetPoint("LEFT", b, "RIGHT", 8, 0); say:SetWidth(210); say:SetWordWrap(true)
    local function key() b:SetText(TK.Key() or "Set key") end
    b:SetScript("OnClick", function() TK.CatchKey(b, function(t) say:SetText(t or ""); key() end) end)
    b:SetScript("OnHide", function() if b.catching then b.catching() end end)
    key()
    refresh[#refresh + 1] = key
    p.y = p.y - 32
  end
  check(p, "Quick look with the mouse over it", function() return TK.Cfg().look ~= false end, function(v) TK.Cfg().look = v end,
    "The step you're on and the next three, without bringing the guide back.")
  check(p, "Quick look when the step changes, for 5 seconds", function() return TK.Cfg().peek ~= false end, function(v) TK.Cfg().peek = v end)
  for _, a in ipairs({ { "fight", "Tuck away by itself in a fight", "It comes back when the fight is over. The boss window stays." },
    { "map", "Tuck away by itself while the map is open" }, { "city", "Tuck away by itself in cities and inns" } }) do
    check(p, a[2], function() return TK.Cfg().auto[a[1]] == true end, function(v) TK.Cfg().auto[a[1]] = v or nil; TK.Check(v and a[1] or nil) end, a[3])
  end
  group(p, "Arrow")
  note(p, "EverArrow (it comes with Questicus) shows the way: the arrow, the heads up, the line on the map and the marker in the world.", 2)
  buttons(p, { { "EverArrow settings", 150, function() frame:Hide(); Q.Arrow.Settings() end, "The arrow, the heads up and the marker in the world (also /everarrow)." } })
  check(p, "Show the minimap button", function() return not db.minimap.hide end,
    function(v) db.minimap.hide = not v; if Q.Minimap then Q.Minimap:Refresh() end end)
  buttons(p, {
    { "Setup questions again", 160, function() frame:Hide(); Q.Survey:Show() end, "Answer the setup questions again: play style, quests, gear, helpers." },
    { "Rebuild route", 110, function() Q.Planner:Build() end, "Works the route out again now." },
    { "Unskip all", 90, function() SlashCmdList.QUESTICUS("unskip") end, "Brings back every quest and step you skipped." },
  })
  buttons(p, {
    { "Gear guide", 110, function() frame:Hide(); Q.GearGuide.Show() end, "What to wear at 60 and where to get it (also /qc bis)." },
    { "Profession guide", 130, function() frame:Hide(); Q.ProfGuide.Show() end, "From your skill to 300, step by step (also /qc prof)." },
    { "Grind mode", 110, function() frame:Hide(); Q.Grind.Show() end, "The best places to kill mobs of your level (also /qc grind)." },
  })
  buttons(p, { { "Edit layout and look", 180, function() Q.Layout:Enter() end, "Move and resize the guide, the arrow, the quest tracker and the pop-ups on a grid, and change how each looks (also /qc layout)." } })

  -- Look: theme, borders, corners, transparency and colours of your own, for every Questicus window
  p = page("Look", "How every Questicus window looks. Changes show straight away.")
  -- EllesmereUI installed: Ellesmere mode (Ellesmere.lua) - its look, its Unlock Mode, its quest tracker
  if Q.Ellesmere and Q.Ellesmere.Present() then
    group(p, "Ellesmere mode")
    check(p, "Questicus in EllesmereUI's style", function() return Q.Ellesmere.On() end, function(v)
      db.ellesmere = v and true or false
      Q.Ellesmere.Apply()
      applyLook()
    end, "EllesmereUI's colours, font and panels on every Questicus window, Questicus' windows in its Unlock Mode, and its quest tracker. The theme below doesn't apply while this is on.")
    choice(p, "Quest tracker", { { "ellesmere", "EllesmereUI's", "EllesmereUI's quest tracker shows your quests; Questicus keeps your route's quests watched in it, the current step's first, and adds the route step and its quest menu (right-click) to each row." },
      { "questicus", "Questicus'", "Questicus' own quest tracker, in EllesmereUI's style - with its quest menu, route buttons and dungeon boxes. (It keeps EllesmereUI's quest tracker hidden, so there's one tracker.)" } },
      Q.Ellesmere.TrackerChoice, function(v)
        db.ellesmereTracker = v
        Q.Ellesmere.Apply()
      end, 110)
  end
  local themes, borders = {}, {}
  for i, t in ipairs(T.THEMES) do
    local k = t[4] or T.CLASSIC
    themes[i] = { t[1], t[2], t[3], function(b)
      rect(b, 7, 7, 124, 34, { 0, 0, 0 }); rect(b, 8, 8, 122, 32, k.bg); rect(b, 8, 8, 122, 7, k.head1)
      rect(b, 12, 10, 30, 2, k.accent); rect(b, 14, 20, 84, 3, k.gold); rect(b, 14, 27, 104, 2, k.text, 0.8); rect(b, 14, 33, 66, 2, k.dim)
    end }
  end
  for i, b in ipairs(T.BORDERS) do borders[i] = { b[1], b[2] } end
  group(p, "Theme")
  cards(p, themes, T.ThemeKey, function(v) look().theme = v; look().square = nil; applyLook() end, 62)
  local HB = Q.Hub
  group(p, "Side bar")
  local function mock(kind) return function(b)
    local a, d, g = T.c.accent, T.c.dim, T.c.gold
    if kind == "beside" then for k = 0, 4 do rect(b, 10, 8 + k * 7, 5, 5, k == 1 and a or d, 0.9) end
    else for k = 0, 7 do rect(b, 22 + k * 8, kind == "inside" and 10 or 35, 5, 5, k == 2 and a or d, 0.9) end end
    local y0 = kind == "inside" and 19 or 9
    rect(b, 22, y0, 86, 3, g); rect(b, 22, y0 + 7, 96, 2, T.c.text, 0.8)
    if kind ~= "hover" then rect(b, 22, y0 + 13, 70, 2, d) rect(b, 22, y0 + 18, 82, 2, d) end
  end end
  cards(p, { { "beside", "Beside the guide", "Every page of the big window as an icon, in a column next to the guide.", mock("beside") },
    { "inside", "Inside the guide", "The icons in a row under the guide's title.", mock("inside") },
    { "hover", "Icons on mouse-over", "Only the step you're on; the icons come up under it when the mouse is there. The route list is hidden.", mock("hover") } },
    HB.Bar, function(v) HB.Cfg().bar, HB.Cfg().barWas = v, v; Q.Guide:Refresh() end, 62)
  check(p, "Show the side bar", function() return HB.Bar() ~= "off" end, function(v) HB.Cfg().bar = not v and "off" or HB.Cfg().barWas; Q.Guide:Refresh(); applyLook() end)
  choice(p, "Beside the guide, on its", { { "left", "Left" }, { "right", "Right" } }, HB.RailSide, function(v) HB.Cfg().side = v; Q.Guide:Refresh(); HB.Rail() end, 72)
  check(p, "Names on the mouse", function() return HB.Cfg().names ~= false end, function(v) HB.Cfg().names = v end, "The side bar's icons say what they are.")
  group(p, "The big window")
  slider(p, "Window size", 0.6, 1.4, 0.05, function() return HB.Cfg().scale or 1 end, function(v)
    HB.Cfg().scale = v
    -- (not while the slider in it is held: the window would run away under the mouse)
    Q.Throttle("hubscale", 0.6, function() local f = HB.Frame(); if f then f:SetScale(HB.Cfg().scale or 1) end end)
  end)
  check(p, "Each guide in a window of its own", function() return HB.Cfg().own == true end, function(v) HB.Cfg().own = v or nil end,
    "The gear guide, professions, farming, dungeons, secrets and the options open as separate windows, the way they did before the big window.")
  check(p, "Tell me about new blue notes", function() return HB.Cfg().noBlue ~= true end, function(v) HB.Cfg().noBlue = not v or nil end,
    "A line on the Today page when Blizzard has posted something new about WoW: Forever.")
  group(p, "Borders and corners")
  choice(p, "Borders", borders, function() return look().border or "theme" end, function(v) look().border = v; applyLook() end, 64)
  choice(p, "Corners", { { false, "Rounded" }, { true, "Square" } }, function() return T.Square() end,
    function(v) look().square = v; applyLook() end, 80)
  slider(p, "Transparency", 0, 0.8, 0.05, function() return 1 - (look().alpha or 1) end, function(v) look().alpha = 1 - v; T.Apply() end)
  note(p, "Transparency is for the windows you look through while playing: the guide, the quest tracker, bosses, collectibles.", 2)
  group(p, "Colours of your own")
  note(p, "Click a colour to pick it on the colour wheel. Right-click it to go back to the theme's colour.")
  local sw = {}
  for i, r in ipairs(T.ROLES) do
    idx(p, r[2], nil, p.y - math.floor((i - 1) / 4) * 26)
    local key = r[1]
    local b = T.Swatch(p, r[2], function() return T.c[key] end, function(cr, cg, cb)
      local lk = look()
      lk.colors = lk.colors or {}
      lk.colors[key] = { cr, cg, cb }
      T.Apply()
      for _, o in ipairs(sw) do o:Refresh() end
    end, function()
      local lk = look()
      if lk.colors then lk.colors[key] = nil end
      applyLook()
    end, 108, function()
      local prev = look().colors and look().colors[key]
      return function()
        local lk = look()
        if prev or lk.colors then lk.colors = lk.colors or {}; lk.colors[key] = prev end
        applyLook()
      end
    end)
    b:SetPoint("TOPLEFT", 8 + ((i - 1) % 4) * 112, p.y - math.floor((i - 1) / 4) * 26)
    sw[i] = b
    refresh[#refresh + 1] = function() b:Refresh() end
  end
  p.y = p.y - math.ceil(#T.ROLES / 4) * 26 - 4
  buttons(p, {
    { "Reset colours", 120, function() look().colors = nil; applyLook() end, "Back to the theme's own colours." },
    { "Reset the look", 120, function()
      local lk = look()
      lk.theme, lk.border, lk.square, lk.alpha, lk.colors = nil, "theme", nil, 1, nil
      applyLook()
    end, "The main theme with its own borders and corners, no transparency, no colours of your own." },
    { "Edit layout and look", 180, function() Q.Layout:Enter() end, "Move and resize the guide, the arrow, the quest tracker and the pop-ups on a grid, and change how each looks (also /qc layout)." },
  })

  -- Arrow: EverArrow's (it comes with Questicus and does all the way-finding)
  p = page("Arrow", "The arrow, its heads up, the line on the map and the marker in the world are EverArrow's.")
  note(p, "EverArrow comes with Questicus and shows the way to every step of your route: round walls and along roads, with flights, boats and your hearthstone. Its shape, colours, heads up, marker in the world and where its windows sit are in its own settings.", 4)
  buttons(p, { { "EverArrow settings", 150, function() frame:Hide(); Q.Arrow.Settings() end, "Also /everarrow." } })

  -- 2. Automation: everything Questicus does on its own (all of it off until you turn it on)
  p = page("Automation", "What Questicus does for you on its own. Hold Shift while talking to someone to do it yourself once.")
  group(p, "Quest givers")
  check(p, "Accept route quests automatically", function() return pr().autoAccept end, function(v) pr().autoAccept = v end,
    "Quests on your route are accepted when you talk to the quest giver. Escort quests always ask first.")
  check(p, "Hand in quests automatically", function() return pr().autoTurnIn end, function(v) pr().autoTurnIn = v end,
    "Finished quests are handed in when you talk to the quest giver.")
  check(p, "Suggest the best reward", function() return pr().autoReward end, function(v) pr().autoReward = v end,
    "The reward that's the biggest upgrade for you (or sells for the most) - you confirm it before the quest is handed in.")
  group(p, "Travel")
  check(p, "Take the flight automatically", function() return Q.prefs.autoFly == true end,
    function(v) Q.prefs.autoFly = v end, "Talking to the flight master of a fly step takes the flight. Hold Shift to choose yourself.")

  -- 3. Questing
  p = page("Questing", "Which quests and travel the route uses.")
  group(p, "Travel")
  check(p, "Use flight paths in the route", function() return Q.prefs.flights ~= false end,
    function(v) Q.prefs.flights = v; Q.Planner:Build() end, "Flies when it beats running, with the flight masters you know. Unknown ones nearby become a step.")
  check(p, "Use my hearthstone in the route", function() return Q.prefs.hearth ~= false end,
    function(v) Q.prefs.hearth = v; Q.Planner:Build() end, "Hearths when it's ready and gets you to the next step faster (Hearthstone button on the step).")
  group(p, "Route")
  check(p, "At level 60, ask what I want to do", function() return Q.prefs.todayMenu ~= false end,
    function(v) Q.prefs.todayMenu = v; Q:Send("QC_PREFS_CHANGED") end, "The guide shows a menu instead of a route until you choose: gear up, farm, a dungeon, quests, professions or secrets.")
  check(p, "Quest the zone I'm in first", function() return Q.prefs.stayInZone ~= false end,
    function(v) Q.prefs.stayInZone = v; Q:Send("QC_PREFS_CHANGED") end, "The quests of the zone you're in come before moving on to the next one.")
  check(p, "Unguided: only my current quests", function() return Q.prefs.unguided == true end,
    function(v) Q.prefs.unguided = v; Q:Send("QC_PREFS_CHANGED") end, "The route only finishes and hands in the quests you already have - it never suggests new ones to pick up.")
  for _, it in ipairs({
      { "explore", "Explore the whole zone along the way", "Uncovers every area of the zone you're questing in (exploration XP, the Explorer achievements)." },
      { "books", "Library books", "Picks up library books in each zone and hands them in for the rewards." },
      { "secrets", "Secrets and hidden quests", "WoW Forever's secret chains and hidden quests: sleeping bag, torch, Alcaz and more." },
      { "companions", "Companions from vendors", "Routes you to vendors that sell companions (pets) you don't have yet, when you can afford them." } }) do
    local k = it[1]
    check(p, it[2], function() return Q.WantExtra(k) end, function(v)
      Q.prefs[k] = v and true or false
      Q:Send("QC_PREFS_CHANGED")
    end, it[3])
  end
  -- (request R-2 from the EverArrow chat: EverArrow leads; the node filter button is next to Pause on the guide)
  check(p, "Gather herbs and ore along the way", function() return Q.Gather and Q.Gather.On() end,
    function(v) if Q.Gather then Q.Gather.SetOn(v) end end,
    "The way veers a little to herb and ore spots near your path; at each spot EverArrow checks whether a node is up, leads you onto it, then back to your step. Needs Herbalism or Mining. Pick the nodes with the herb button next to Pause.")
  check(p, "Include escort quests", function() return Q.prefs.escort ~= false end,
    function(v) Q.prefs.escort = v; Q:Send("QC_PREFS_CHANGED") end, "Escort quests are marked green on the route and always ask before they start.")
  check(p, "Include PvP and battleground quests", function() return Q.prefs.pvp == true end,
    function(v) Q.prefs.pvp = v; Q:Send("QC_PREFS_CHANGED") end, "Off: Warsong Gulch, Arathi Basin, Alterac Valley, Darkspear Islands and other PvP quests are left out.")
  -- (the same choice as the setup's gear page, so it can change without answering the setup again)
  group(p, "Gear")
  choice(p, "Upgrades", { { "route", "Route me to them", "Quests and vendors with upgrades get a higher priority." },
    { "onway", "Only on the way", "Show upgrades, but never detour for them." },
    { "off", "Don't bother", "The route never goes after gear upgrades - quests and vendors are picked for XP and the way alone." } },
    function() return Q.prefs.gear or "route" end,
    function(v) Q.prefs.gear = v; Q:Send("QC_PREFS_CHANGED") end, 100)
  check(p, "Show scores on item tooltips", function() return Q.GearWhy.TipOn() end, function(v) Q.prefs.gearTip = v end,
    "On gear: its score for your spec, the gain over what you wear, its place among the options for that slot, and your other specs. Hold Shift for the stats behind it.")
  group(p, "Group")
  check(p, "Ask to follow the party leader's route", function() return Q.prefs.partySync ~= false end,
    function(v) Q.prefs.partySync = v; if not v and Q.Party and Q.Planner.sync then Q.Party.Stop() end end,
    "Joining a group whose leader uses Questicus asks whether you want to follow the leader's route: the leader's quests in the leader's order, whatever your level or settings. /qc sync follows or stops.")

  -- 4. Map
  p = page("Map & minimap", "What Questicus draws on the world map and the minimap.")
  group(p, "World map")
  check(p, "Questicus bar on the map", function() return Q.MapBar.On() end, function(v) Q.MapBar.Set(v) end,
    "Along the bottom of the world map: the step you're on, Skip, Pause, the list of steps and Questicus' pages.")
  check(p, "Show the route on the map", function() return db.pins.world end, function(v) db.pins.world = v; Q.Pins:RefreshWorld() end)
  check(p, "Quest objectives (like Questie)", function() return db.pins.objectives ~= false end,
    function(v) db.pins.objectives = v; Q.Pins:RefreshWorld() end,
    "Every open objective of the quests in your log, with an icon for what to do there, and a ? where finished quests are handed in.")
  check(p, "Every quest you can pick up", function() return db.pins.others end, function(v) db.pins.others = v; Q.Pins:RefreshWorld() end)
  check(p, "Shade the area objectives can be in", function() return db.pins.areas ~= false end,
    function(v) db.pins.areas = v; Q.Pins:RefreshWorld() end)
  check(p, "Rares and notable drops", function() return pr().collectibles end, function(v) pr().collectibles = v; Q.Pins:RefreshWorld() end)
  check(p, "Collectibles tracker", function() return pr().collectTracker end, function(v) pr().collectTracker = v or nil end,
    "Your companions, mounts, toys, secrets and library books: what you have, where the rest come from, and a click puts one on your route. Tells you in chat when you get a new one. (/qc collectibles)")
  buttons(p, { { "Open the collectibles tracker", 220, function() if Q.Collectibles then Q.Collectibles:Show() end end } })
  size(p, "Icon size", function() return db.pins.size end, function(v) db.pins.size = v; Q.Pins:RefreshWorld() end)
  group(p, "Minimap")
  check(p, "Show the minimap button", function() return not db.minimap.hide end,
    function(v) db.minimap.hide = not v; if Q.Minimap then Q.Minimap:Refresh() end end)
  check(p, "Show the route on the minimap", function() return db.pins.minimap end, function(v) db.pins.minimap = v end)
  check(p, "Route lines on the minimap", function() return db.pins.mmRoute ~= false end,
    function(v) db.pins.mmRoute = v end, "Your next steps as lines on the minimap, and the paths of mobs that walk around.")
  buttons(p, { { "Questicus Maps settings", 180, function() frame:Hide(); Q.MapSettings() end, "The stitched world map's own settings (also /qc map)." } })

  -- Icons: themes for every map / minimap icon, and each kind on its own (Icons.lua)
  p = page("Icons", "Every icon Questicus puts on the world map and the minimap. Pick a theme, then change any kind of icon on its own: five pictures each, and a size.")
  local IC = Q.Icons
  local themeOpts = {}
  for i, th in ipairs(IC.THEMES) do
    themeOpts[i] = { th[1], th[2], th[3] }
  end
  local iconRows = {}
  local function refreshIcons() for _, f in ipairs(iconRows) do f() end end
  choice(p, "Theme", themeOpts, function() return IC.Custom() and "custom" or IC.Theme()[1] end,
    function(v) IC.SetTheme(v); refreshIcons() end, 80, 60)
  note(p, "A theme sets every icon below. Change one afterwards and the theme shows as yours.")
  check(p, "Coloured ring under route step icons", function() return IC.Ring() end, function(v)
    IC.Cfg().ring = v; IC.Changed()
  end, "The route's colour behind each step's icon on the map and minimap (the step you're on, then the next ones).")
  group(p, "Each kind of icon")
  for _, kind in ipairs(IC.KINDS) do
    local key = kind[1]
    idx(p, kind[2], kind[3])
    local row = CreateFrame("Frame", nil, p)
    row:SetSize(460, 30)
    row:SetPoint("TOPLEFT", 8, p.y)
    local lab = T.Text(row, 12)
    lab:SetPoint("LEFT", 0, 0)
    lab:SetWidth(126)
    lab:SetJustifyH("LEFT")
    lab:SetText(L[kind[2]])
    local hit = CreateFrame("Frame", nil, row)
    hit:SetAllPoints(lab)
    hit:EnableMouse(true)
    hit:SetScript("OnEnter", function(s)
      GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
      GameTooltip:AddLine(L[kind[2]], 1, 0.82, 0.3)
      GameTooltip:AddLine(L[kind[3]], 0.9, 0.9, 0.9, true)
      GameTooltip:Show()
    end)
    hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local btns = {}
    for v = 1, 5 do
      local b = CreateFrame("Button", nil, row)
      b:SetSize(26, 26)
      b:SetPoint("LEFT", 130 + (v - 1) * 30, 0)
      b.bg = T.RFill(b, T.c.bg2, 4)
      T.Border(b, T.c.line, 4)
      b.pic = b:CreateTexture(nil, "ARTWORK")
      b.pic:SetPoint("TOPLEFT", 3, -3)
      b.pic:SetPoint("BOTTOMRIGHT", -3, 3)
      b:SetScript("OnClick", function()
        if b.off then return end
        IC.SetPick(key, v); refreshIcons()
      end)
      b:SetScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        local th = IC.THEMES[v]
        GameTooltip:AddLine(L[kind[2]] .. " - " .. L[th[2]], 1, 0.82, 0.3)
        GameTooltip:Show()
      end)
      b:SetScript("OnLeave", function() GameTooltip:Hide() end)
      btns[v] = b
    end
    local sl = T.Slider(row, 0.6, 1.6, 0.1, function() return IC.Scale(key) end, function(val) IC.SetScale(key, val) end, nil, 90)
    sl:SetPoint("LEFT", 286, 0)
    iconRows[#iconRows + 1] = function()
      local pick = IC.Pick(key)
      for v, b in ipairs(btns) do
        local path, atlas = IC.Preview(key, v)
        b.off = (path == nil and atlas == nil)
        if atlas then b.pic:SetAtlas(atlas) else b.pic:SetTexture(path or IC.Preview(key, 1)); b.pic:SetTexCoord(0, 1, 0, 1) end
        if b.pic.SetDesaturated then b.pic:SetDesaturated(b.off) end
        b.pic:SetAlpha(b.off and 0.35 or 1)
        if key == "spot" or key == "mobOther" then b.pic:SetVertexColor(0.25, 0.82, 0.79) else b.pic:SetVertexColor(1, 1, 1) end
        local on = v == pick
        T.SetBorderColor(b, on and T.c.accent[1] or T.c.line[1], on and T.c.accent[2] or T.c.line[2], on and T.c.accent[3] or T.c.line[3], on and 1 or 0.5)
      end
      sl.Refresh()
    end
    p.y = p.y - 32
  end
  refresh[#refresh + 1] = refreshIcons
  buttons(p, { { "Reset the icons", 140, function() IC.Reset(); refreshIcons(); for _, f in ipairs(refresh) do f() end end,
    "The Questicus theme, every icon at its normal size." } })

  -- 4. Tracker & alerts
  p = page("Tracker & alerts", "Your quest list on the screen, pop-ups and the marks over mobs.")
  group(p, "Quest tracker")
  check(p, "Show the quest tracker", function() return Q.Tracker.cfg().on end,
    function(v) Q.Tracker.cfg().on = v; Q.Tracker:ApplyBlizzard(); Q.Tracker:Refresh() end,
    "Your quest log with progress bars, in Questicus' look. Right-click a quest to focus it or add it to your route.")
  buttons(p, { { "Tracker settings", 130, function() Q.Tracker:Settings() end, "Size, what it shows, folding (also the cog in its title)." } })
  group(p, "Pop-ups")
  check(p, "Pop-ups for quest items and objective progress", function() return db.popups.on end,
    function(v) db.popups.on = v end, "Shift-drag a pop-up to move them. Right-click one to close it. /qc popuptest shows one.")
  check(p, "Play a sound with them", function() return db.popups.sound end, function(v) db.popups.sound = v end)
  group(p, "Nameplates")
  check(p, "Marks over mobs you need and quest NPCs", function() return db.marks.plates end,
    function(v) db.marks.plates = v; Q.Marks:RefreshPlates() end, "An X over mobs your quests need, a star over quest givers.")

  -- 5. Dungeons
  p = page("Dungeons", "The boss window: what the guide's window turns into inside a dungeon.")
  check(p, "Boss window in dungeons", function() return db.bossTracker ~= false end,
    function(v) db.bossTracker = v; Q.Guide:Refresh() end, "Inside a dungeon the guide shows the run: time, gold and XP, the bosses with their loot, what makes them come, and the next steps.")
  choice(p, "Its size", { { "small", "Small", "One line: time, gold, XP and the next bosses. Click a head for his loot." }, { "normal", "Normal", "The boss you're on with his loot, and the next steps." },
    { "large", "Large", "Every boss with his loot." } }, function() return Q.RunWindow.Size() end, function(v) Q.RunWindow.SetSize(v) end, 72)
  slider(p, "Its transparency", 0, 0.8, 0.05, function() return 1 - Q.RunWindow.Alpha() end, function(v) Q.RunWindow.Cfg().alpha = 1 - v; Q.RunWindow.Draw() end)
  note(p, "Drag its bottom-right corner to resize it. Right-click the corner: back to the automatic size.")
  check(p, "Step by step through dungeons", function() return Q.prefs.runGuide ~= false end,
    function(v) if v then Q.prefs.runGuide = nil else Q.prefs.runGuide = false end; Q:Send("QC_PREFS_CHANGED") end, "Inside a dungeon the route is the run itself: bosses, doors, quest spots, then the way out. EverArrow leads you and shows it on its map.")
  buttons(p, { { "Run history", 110, function() SlashCmdList.QUESTICUS("runs") end, "Every dungeon run: time, gold, XP and loot (also /qc runs)." } })

  -- 6. Stat weights
  p = page("Stat weights", "How much each stat is worth to you. Questicus uses these to find gear upgrades and pick quest rewards.")
  local G = Q.Gear
  local roleNow = function() return G:Role() end
  local roles = {}
  for _, r in ipairs(G.ROLES[Q.player.class] or { "melee" }) do roles[#roles + 1] = { r, G.RoleName(r) } end
  local wrows, wnote = {}, nil
  local function refreshWeights()
    local role = roleNow()
    local stats = G:RoleStats(role)
    local mine = G.CustomWeights(role)
    for i, r in ipairs(wrows) do
      local k = stats[i]
      r:SetShown(k ~= nil)
      if k then
        r.stat = k
        r.label:SetText(L[G.STAT_NAMES[k] or k])
        local v = G:Weights(role)[k] or 0
        r.box:SetText(("%g"):format(math.floor(v * 1000 + 0.5) / 1000))
        local d = G.DefaultWeight(role, k)
        r.label:SetTextColor(math.abs(v - d) > 1e-6 and 1 or 0.9, math.abs(v - d) > 1e-6 and 0.82 or 0.9, math.abs(v - d) > 1e-6 and 0.3 or 0.9)
      end
    end
    if wnote then
      wnote:SetText(mine and L["Your own weights for this spec (gold = changed from the default). The ones you didn't change go on following your level."]
        or (L["The defaults for your spec and level, adjusted by your stat priority from the setup questions. Change any number to use your own."]
          .. " " .. G.SourceText(role) .. "."))
    end
  end
  if #roles > 1 then
    group(p, "Your spec")
    local seg = T.Segments(p, roles, roleNow, function(v) G.PickSpec(v); G:Changed(); refreshWeights() end, #roles > 3 and 112 or 130)
    seg:SetPoint("TOPLEFT", 8, p.y)
    refresh[#refresh + 1] = seg.Refresh
    p.y = p.y - 32
  end
  group(p, "Worth per point")
  local top = p.y
  for _, k in ipairs(G:RoleStats(roleNow()) or {}) do idx(p, G.STAT_NAMES[k] or k, "Worth per point", top) end
  -- three columns (27 stats at most: every stat plus a role's own weapon damage); a label too long for
  -- its column is cut short, the whole name shows when the mouse is over it
  local NROW = 27
  for i = 1, NROW do
    local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
    local r = CreateFrame("Frame", nil, p)
    r:SetSize(146, 22)
    r:SetPoint("TOPLEFT", 8 + col * 151, top - row * 24)
    r.label = T.Text(r, 10)
    r.label:SetPoint("LEFT")
    r.label:SetWidth(96)
    r.label:SetWordWrap(false)
    r:EnableMouse(true)
    r:SetScript("OnEnter", function(s)
      if not s.stat then return end
      GameTooltip:SetOwner(s, "ANCHOR_TOP")
      GameTooltip:SetText(L[G.STAT_NAMES[s.stat] or s.stat], 1, 1, 1)
      if G.PCT_STATS[s.stat] then GameTooltip:AddLine(L["Worth per 1%"], 0.8, 0.8, 0.8) end
      if s.stat == "HASTE" then GameTooltip:AddLine(L["Worth per point of haste rating"], 0.8, 0.8, 0.8) end
      if s.stat == "HIT" then
        local cap = Q.GearWeights.HitCap(Q.player.class, roleNow(), Q.player.level)
        if cap > 0 then GameTooltip:AddLine(L("Counts in full up to %d%% from gear at your level", cap), 0.8, 0.8, 0.8, true) end
      end
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local box = CreateFrame("EditBox", nil, r)
    box:SetSize(46, 20)
    box:SetPoint("RIGHT")
    box:SetAutoFocus(false)
    box:SetFontObject(GameFontHighlightSmall)
    box:SetJustifyH("CENTER")
    box:SetMaxLetters(7)
    T.RFill(box, T.c.bg2, 4)
    local function commit(self)
      local v = tonumber(self:GetText())
      if v and r.stat then G.SetWeight(roleNow(), r.stat, v) end
      self:ClearFocus()
      refreshWeights()
    end
    box:SetScript("OnEnterPressed", commit)
    box:SetScript("OnEditFocusLost", function(self) if self.dirty then self.dirty = false; commit(self) end end)
    box:SetScript("OnTextChanged", function(self, user) if user then self.dirty = true end end)
    box:SetScript("OnEscapePressed", function(self) self.dirty = false; self:ClearFocus(); refreshWeights() end)
    -- mouse wheel over the number: up / down by a step that fits its size
    box:EnableMouseWheel(true)
    box:SetScript("OnMouseWheel", function(self, delta)
      if not r.stat then return end
      local v = tonumber(self:GetText()) or 0
      local step = v >= 5 and 1 or (v >= 0.5 and 0.1 or 0.01)
      G.SetWeight(roleNow(), r.stat, math.max(0, v + delta * step))
      refreshWeights()
    end)
    r.box = box
    wrows[i] = r
  end
  p.y = top - math.ceil(NROW / 3) * 24 - 4
  wnote = T.Text(p, 10, T.c.dim)
  wnote:SetPoint("TOPLEFT", 8, p.y)
  wnote:SetWidth(440)
  wnote:SetJustifyH("LEFT")
  p.y = p.y - 28
  buttons(p, { { "Back to defaults", 130, function() G.ResetWeights(roleNow()); refreshWeights() end,
    "Forget your own weights for this role and use the defaults again." } })
  refresh[#refresh + 1] = refreshWeights

  -- Waypoints of your own (Way.lua): read by Questicus, led to by EverArrow
  local bc = function() return db.beacon end
  p = page("Waypoint", "Waypoints of your own: /way and the minimap. EverArrow leads you to them.")
  group(p, "Your own waypoints")
  check(p, "Ctrl-click the minimap: a waypoint there", function() return bc().minimapPins ~= false end, function(v) bc().minimapPins = v end)
  buttons(p, {
    { "Paste /way lines", 130, function() frame:Hide(); Q.Way.ShowPaste() end, "Put in a list of /way lines: followed one after the other." },
    { "Clear my waypoints", 140, function() Q.Way.Command("clear") end, "Back to the route." },
  })
  note(p, "The arrow, the line, the marker in the world and following pins you put on the map or click in chat are EverArrow's: Arrow > EverArrow settings.", 2)

  -- Language: every language the game comes in; a language needs its pack (a separate download)
  p = page("Language", "The language Questicus uses. English is built in; every other language is a small language pack that comes with Questicus and only loads when you pick it.")
  do
    local pick = T.Button(p, "", 230, 24)
    pick:SetPoint("TOPLEFT", 8, p.y)
    local lbl = T.Text(p, 12)
    lbl:SetPoint("LEFT", pick, "RIGHT", 10, 0)
    local function nameOf(code)
      if code == "auto" then
        local g = Q.GameLang()
        for _, l in ipairs(Q.LANGS) do if l.code == g then return L("Automatic (the game's language: %s)", l.name) end end
        return L["Automatic (the game's language)"]
      end
      for _, l in ipairs(Q.LANGS) do if l.code == code then return l.name end end
      return code
    end
    local menu
    local rows = {}
    local note = T.Text(p, 11, T.c.dim)
    local reload = T.Button(p, L["Reload now"], 110, 24)
    reload:SetScript("OnClick", function() if C_UI and C_UI.Reload then C_UI.Reload() elseif ReloadUI then ReloadUI() end end)
    reload:Hide()
    local function usable(code)
      if code == "auto" then return true end
      return Q.LangPack(code) == "loaded" and Q.LangFontOK(code)
    end
    local function refreshLang()
      pick:SetText(nameOf(QuesticusDB.lang or "auto") .. "  v")
      local chosen = QuesticusDB.lang or "auto"
      local inUse = Q.Lang()
      local want = chosen == "auto" and Q.GameLang() or chosen
      reload:SetShown(want ~= inUse and usable(want))
      for _, r in ipairs(rows) do r.Refresh() end
    end
    pick:SetScript("OnClick", function(self)
      if menu and menu:IsShown() then menu:Hide(); return end
      if not menu then
        menu = CreateFrame("Frame", nil, self)
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        T.RFill(menu, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.98 }, 6)
        T.Border(menu, T.c.line, 6)
        local opts = { { code = "auto" } }
        for _, l in ipairs(Q.LANGS) do opts[#opts + 1] = l end
        menu:SetSize(260, 8 + #opts * 22)
        menu.items = {}
        for i, o in ipairs(opts) do
          local b = CreateFrame("Button", nil, menu)
          b:SetSize(248, 20)
          b:SetPoint("TOPLEFT", 6, -4 - (i - 1) * 22)
          b.t = T.Text(b, 12)
          b.t:SetPoint("LEFT", 6, 0)
          b.code = o.code
          b:SetScript("OnClick", function(btn)
            if not usable(btn.code) then return end
            QuesticusDB.lang = btn.code
            menu:Hide()
            refreshLang()
          end)
          b:SetScript("OnEnter", function(btn)
            if usable(btn.code) then return end
            GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
            GameTooltip:SetText(Q.LangPack(btn.code) == "off" and L["Its language pack is installed but turned off in the AddOns list."]
              or (not Q.LangFontOK(btn.code) and L["Needs the game itself in this language (its letters come with the game's font)."])
              or L["Its language pack is missing - reinstall Questicus (the packs come with it)."], 1, 1, 1, 1, true)
            GameTooltip:Show()
          end)
          b:SetScript("OnLeave", function() GameTooltip:Hide() end)
          menu.items[i] = b
        end
      end
      for _, b in ipairs(menu.items) do
        b.t:SetText(nameOf(b.code))
        local ok = usable(b.code)
        b.t:SetTextColor(ok and 0.95 or 0.45, ok and 0.9 or 0.45, ok and 0.85 or 0.45)
      end
      menu:ClearAllPoints()
      menu:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, -2)
      menu:Show()
    end)
    p.y = p.y - 34
    group(p, "Languages")
    for _, l in ipairs(Q.LANGS) do
      idx(p, l.name)
      local r = CreateFrame("Frame", nil, p)
      r:SetSize(440, 18)
      r:SetPoint("TOPLEFT", 8, p.y)
      r.name = T.Text(r, 12)
      r.name:SetPoint("LEFT", 0, 0)
      r.state = T.Text(r, 11, T.c.dim)
      r.state:SetPoint("LEFT", 190, 0)
      function r.Refresh()
        local st = Q.LangPack(l.code)
        local ok = st == "loaded" and Q.LangFontOK(l.code)
        r.name:SetText(l.name .. (Q.Lang() == l.code and ("  " .. Q.Color("40ff40", L["(in use)"])) or ""))
        r.name:SetTextColor(ok and 0.95 or 0.45, ok and 0.9 or 0.45, ok and 0.85 or 0.45)
        r.state:SetText(l.code == "enUS" and L["Built in"]
          or (st == "loaded" and not Q.LangFontOK(l.code) and L["Installed - needs the game in this language"])
          or (st == "loaded" and L["Installed"]) or (st == "off" and L["Installed, turned off in the AddOns list"])
          or L["Language pack not installed"])
      end
      rows[#rows + 1] = r
      p.y = p.y - 19
    end
    p.y = p.y - 8
    note:SetPoint("TOPLEFT", 8, p.y)
    note:SetWidth(440)
    note:SetJustifyH("LEFT")
    note:SetText(L["Every language comes with Questicus: each is a small language pack in your AddOns list (Questicus - Deutsch, Questicus - Français, ...) that only loads when you pick it. A greyed-out language's pack is turned off in the AddOns list or missing - turn it on, or reinstall Questicus. Spot a translation that needs correcting? Leave a comment on the Questicus page or contact me."])
    p.y = p.y - 64
    reload:SetPoint("TOPLEFT", 8, p.y)
    reload.tip = L["A new language takes effect after a reload."]
    p.y = p.y - 32
    refresh[#refresh + 1] = refreshLang
  end

  -- 8. Advanced
  p = page("Advanced", "Recording and database helpers. You can leave these alone.")
  check(p, "Help fill the database", function() return db.collect ~= false end, function(v) db.collect = v end,
    "Saves where quest objectives count up and what you looted for them. Fills map spots ForeverDB is missing, for you right away and for everyone once your recordings are synced.")
  check(p, "Collection mode (record only, no guiding)", function() return Q.CollectOnly() end, function(v) Q.CollectMode:Set(v) end,
    "Questicus stops guiding and only records: routes you take, quests, XP and rewards, objective spots. For this character.")
  buttons(p, { { "Record a patrol", 130, function() Q.Patrol:Show() end, "Record the path of a mob that walks around (target it, then follow it). Shown as a line on the map." } })
  local meta = T.Text(p, 10, T.c.dim)
  meta:SetPoint("TOPLEFT", 8, p.y - 8)
  meta:SetWidth(440)
  meta:SetJustifyH("LEFT")
  function frame:UpdateMeta()
    local m = Q.Data:Meta()
    local pool = Q.Quests.pool and #Q.Quests.pool or 0
    meta:SetText(L("Questicus %s\nForeverDB %s (%s)\n%d quests possible for this character",
      Q.version, m and m.build or L["missing"], m and m.hash or "-", pool))
  end

  -- footer
  local ver = T.Text(frame, 10, T.c.dim)
  ver:SetPoint("BOTTOMLEFT", 16, 16)
  ver:SetText(L("Questicus %s  -  /qc help: all commands", Q.version))
  local news = T.Button(frame, L["What's new"], 100, 24)
  news:SetPoint("BOTTOMRIGHT", -14, 10)
  news.tip = L["The patch notes for this version (also /qc news)"]
  news:SetScript("OnClick", function() Q.News:Show(nil) end)

  frame:SetScript("OnShow", function() for _, f in ipairs(refresh) do f() end end)
  -- (inside the big window: a button here that closes the options closes that one too)
  frame.byHub = false
  frame:SetScript("OnHide", function(self)
    if self.host and not self.byHub and not self:IsShown() and Q.Hub and Q.Hub.Shown("options") then Q.Hub.Hide() end
  end)
  Q:On("QC_LOOK", function()
    if not frame:IsShown() then return end
    show(frame.page or 1)
    for _, f in ipairs(refresh) do f() end
  end)
  -- each page as tall as what's on it (it scrolls when that's more than the window), and the
  -- section list fitted to the side panel however many sections there are
  for _, pg in ipairs(pages) do pg:SetHeight(math.max(10, -pg.y + 12)) end
  local step = math.min(30, math.floor(((H - 74) + TABTOP - 2) / math.max(1, #tabs)))
  for i, t in ipairs(tabs) do
    t:SetHeight(math.min(26, step - 2))
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", 4, TABTOP - (i - 1) * step)
  end
  Q.OptionsSearch.Attach(frame, side, index, pages, show)
  function frame.ShowPage(title)
    for i, t in ipairs(tabs) do if t.key == title or t.label:GetText() == title then show(i) return end end
  end
  show(1)
end

-- Questicus Maps' settings (the map's menu, or its options window when the map is off)
function Q.MapSettings()
  local M = _G.QuesticusMap
  if M and M.OpenOptions then M.OpenOptions(); return end
  if SlashCmdList and SlashCmdList.OPENMAP then SlashCmdList.OPENMAP(""); return end   -- (the standalone OpenMap addon)
  Q:Print(L["Questicus Maps isn't running"])
end

-- the options' frame, built if it isn't there yet (peek: only if it is)
function Q.OptionsFrame(peek)
  if not frame and not peek then build(); frame:Hide() end
  return frame
end
function Q:ShowOptions(pageTitle)
  if not frame then build() end
  if pageTitle and frame.ShowPage then frame.ShowPage(pageTitle) end
  if Q.Hub and Q.Hub.Take("options") then return end
  if Q.Hub and Q.Hub.Shown("options") then Q.Hub.Hide() end      -- (windows of their own, chosen a moment ago in the big one)
  T.Embed(frame, nil)
  frame:Show()
  frame:UpdateMeta()
end

-- /qc options        the window
-- /qc options words  the window with those words in its search box
Q:Command("options", "open the options (add words to search them)", function(arg)
  Q:ShowOptions()
  if type(arg) == "string" and arg:find("%S") and frame.Search then frame.Search((arg:gsub("^%s+", ""):gsub("%s+$", ""))) end
end)

-- entry in the game's settings (Esc > Options > AddOns)
Q:On("QC_READY", function()
  if not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
  local panel = CreateFrame("Frame")
  local t = T.Text(panel, 16, T.c.gold)
  t:SetPoint("TOPLEFT", 16, -16)
  t:SetText("Questicus")
  local b = T.Button(panel, L["Open Questicus options"], 180, 24)
  b:SetPoint("TOPLEFT", 16, -48)
  b:SetScript("OnClick", function() Q:ShowOptions() end)
  local mb = T.Button(panel, L["Questicus Maps settings"], 180, 24)
  mb:SetPoint("TOPLEFT", 16, -80)
  mb:SetScript("OnClick", function() if SettingsPanel and HideUIPanel then HideUIPanel(SettingsPanel) end; Q.MapSettings() end)
  local ok, cat = pcall(Settings.RegisterCanvasLayoutCategory, panel, "Questicus")
  if ok and cat then pcall(Settings.RegisterAddOnCategory, cat) end
end)
