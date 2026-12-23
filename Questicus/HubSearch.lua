-- A search box for a page of the big window, with suggestions under it while you type (user 2026-12-23: "Add Search bar to
-- reputations tab with suggestions"). The page says what can be found; the box finds, lists and picks.
local Q = Questicus
local L = Q.L
local T = Q.T
local HB = Q.Hub
local S = {}
HB.Find = S
local min = math.min
local MOST = 8

-- capitals and accents don't matter: "étendard" is found with "etendard", "Оргриммар" with "оргриммар" (Lua's lower() only
-- knows A to Z)
local PLAIN = {}
for plain, list in pairs({ a = "àáâãäåÀÁÂÃÄÅ", c = "çÇ", e = "èéêëÈÉÊË", i = "ìíîïÌÍÎÏ", n = "ñÑ", o = "òóôõöÒÓÔÕÖ", u = "ùúûüÙÚÛÜ", ss = "ß", ["е"] = "ёЁ" }) do
  for ch in list:gmatch("[\194-\244][\128-\191]*") do PLAIN[ch] = plain end
end
do
  local up, low = "АБВГДЕЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯ", "абвгдежзийклмнопрстуфхцчшщъыьэюя"
  local l = {}
  for ch in low:gmatch("[\194-\244][\128-\191]*") do l[#l + 1] = ch end
  local i = 0
  for ch in up:gmatch("[\194-\244][\128-\191]*") do i = i + 1; PLAIN[ch] = l[i] end
end
function S.Fold(s) return ((s or ""):lower():gsub("[\194-\244][\128-\191]*", PLAIN)) end

-- the entries that fit what you typed, best first: { name, more = { other words it is found by }, ... }; .hit = which of those
function S.Match(list, text)
  local ws = {}
  for w in S.Fold(text):gmatch("%S+") do ws[#ws + 1] = w end
  local found = {}
  if #ws == 0 then return found end
  local whole = table.concat(ws, " ")
  for n, e in ipairs(list) do
    local name = S.Fold(e.name)
    local score, hit = 0, nil
    for _, w in ipairs(ws) do
      local at = name:find(w, 1, true)
      if at then score = score + (at == 1 and 20 or name:sub(at - 1, at - 1):find("[%s'%-]") and 14 or 8)
      else
        local ok
        for _, m in ipairs(e.more or {}) do if S.Fold(m):find(w, 1, true) then ok = true; hit = hit or m; break end end
        if not ok then score = nil; break end
        score = score + 2
      end
    end
    if score then
      if name:sub(1, #whole) == whole then score = score + 40 end
      found[#found + 1] = { e = e, s = score, n = n, hit = hit }
    end
  end
  table.sort(found, function(a, b) if a.s ~= b.s then return a.s > b.s end return a.n < b.n end)
  local out = {}
  for i, f in ipairs(found) do f.e.hit = f.hit; out[i] = f.e end
  return out
end

-- one box per page: o = { key, x, y, w, hint, none, list = function() entries end, pick = function(entry) end };
-- an entry: { name, sub, right (text), more }. Nothing typed yet: the first ones of the list
local boxes = {}
function S.Hide() for _, b in pairs(boxes) do b.list:Hide(); b:ClearFocus(); b:Hide() end end
local function build(o)
  local host = HB.Canvas().scroll:GetParent()
  local box = CreateFrame("EditBox", nil, host)
  box.rows, box.found, box.sel, box.focus = {}, {}, 1, false
  box:SetFrameLevel((host:GetFrameLevel() or 1) + 20)
  box:SetHeight(26)
  box:SetAutoFocus(false)
  box:SetFont(T.FONT, 13, "")
  box:SetTextColor(0.95, 0.92, 0.85)
  box:SetTextInsets(26, 22, 0, 0)
  box:SetMaxLetters(40)
  T.RFill(box, { T.c.bg[1] * 0.6, T.c.bg[2] * 0.6, T.c.bg[3] * 0.6, 1 }, 5)
  T.Border(box, T.c.line, 5)
  local glass = box:CreateTexture(nil, "OVERLAY")
  glass:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
  glass:SetSize(14, 14); glass:SetPoint("LEFT", 8, -1); glass:SetVertexColor(0.75, 0.75, 0.75)
  local hint = T.Text(box, 12, T.c.dim)
  hint:SetPoint("LEFT", 26, 0); hint:SetPoint("RIGHT", -22, 0); hint:SetWordWrap(false); hint:SetText(o.hint)
  local clear = CreateFrame("Button", nil, box)
  clear:SetSize(18, 18); clear:SetPoint("RIGHT", -4, 0)
  clear.x = T.Text(clear, 13, T.c.dim); clear.x:SetPoint("CENTER"); clear.x:SetText("x")
  clear:Hide()
  local list = CreateFrame("Frame", nil, box)
  list:SetFrameStrata("DIALOG")
  list:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -3)
  T.RFill(list, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.98 }, 6)
  T.Border(list, T.c.line, 6)
  list:EnableMouse(true)
  list:Hide()
  box.list = list
  local none = T.Text(list, 12, T.c.dim)
  none:SetPoint("TOPLEFT", 10, -9); none:SetText(o.none)
  local function pick(e)
    if not e then return end
    list:Hide(); box:SetText(""); box:ClearFocus()
    o.pick(e)
  end
  local function paint() for i, r in ipairs(box.rows) do r.sel:SetShown(i == box.sel) end end
  function box.Update()
    local text = box:GetText() or ""
    local empty = text:gsub("%s", "") == ""
    hint:SetShown(text == "" and not box.focus)
    clear:SetShown(text ~= "")
    if not box.focus then list:Hide() return end
    local all = o.list()
    box.found = empty and all or S.Match(all, text)
    box.sel = 1
    local n = min(MOST, #box.found)
    if empty and n == 0 then list:Hide() return end
    for i = 1, n do
      local r = box.rows[i]
      if not r then
        r = CreateFrame("Button", nil, list)
        r:SetPoint("TOPLEFT", 5, -5 - (i - 1) * 38); r:SetPoint("RIGHT", list, "RIGHT", -5, 0); r:SetHeight(36)
        r.sel = T.RFill(r, { T.c.accent[1] * 0.35, T.c.accent[2] * 0.35, T.c.accent[3] * 0.35, 1 }, 5)
        r.right = T.Text(r, 12, T.c.accent); r.right:SetPoint("TOPRIGHT", -8, -5)
        r.name = T.Text(r, 13); r.name:SetPoint("TOPLEFT", 8, -4); r.name:SetPoint("RIGHT", r.right, "LEFT", -8, 0)
        r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
        r.sub = T.Text(r, 11, T.c.dim); r.sub:SetPoint("TOPLEFT", 8, -21); r.sub:SetPoint("RIGHT", -8, 0)
        r.sub:SetJustifyH("LEFT"); r.sub:SetWordWrap(false)
        r:SetScript("OnClick", function(s) pick(s.e) end)
        r:SetScript("OnEnter", function(s) box.sel = i; paint() end)
        box.rows[i] = r
      end
      local e = box.found[i]
      r.e = e
      r.name:SetText(e.name); r.right:SetText(e.right or "")
      r.sub:SetText(not empty and e.hit or e.sub or "")
      r:Show()
    end
    for i = n + 1, #box.rows do box.rows[i]:Hide() end
    none:SetShown(n == 0)
    list:SetWidth(math.max(o.w, 330))
    list:SetHeight(n == 0 and 32 or n * 38 + 10)
    list:Show()
    paint()
  end
  local function step(by) local n = min(MOST, #box.found); if n > 0 and list:IsShown() then box.sel = (box.sel - 1 + by) % n + 1; paint() end end
  box:SetScript("OnTextChanged", function() box.Update() end)
  box:SetScript("OnEditFocusGained", function() box.focus = true; box.Update() end)
  box:SetScript("OnEditFocusLost", function()
    box.focus = false
    hint:SetShown((box:GetText() or "") == "")
    -- (not when it was lost to a click on a suggestion: that one still has to arrive)
    if not list:IsMouseOver() then list:Hide() end
  end)
  box:SetScript("OnEnterPressed", function() if list:IsShown() then pick(box.found[box.sel]) end end)
  box:SetScript("OnEscapePressed", function() if (box:GetText() or "") ~= "" then box:SetText("") else box:ClearFocus(); list:Hide() end end)
  box:SetScript("OnTabPressed", function() step(1) end)
  box:SetScript("OnKeyDown", function(_, key) if key == "DOWN" then step(1) elseif key == "UP" then step(-1) end end)
  clear:SetScript("OnClick", function() box:SetText(""); box:ClearFocus(); list:Hide() end)
  return box
end
-- (called with every paint of its page; hidden when the page is left)
function S.Box(o)
  local b = boxes[o.key]
  if not b then b = build(o); boxes[o.key] = b end
  b:ClearAllPoints()
  b:SetPoint("TOPLEFT", HB.Canvas().scroll:GetParent(), "TOPLEFT", o.x, -o.y)
  b:SetWidth(o.w)
  if not b:IsShown() then b:Show() end
  return b
end
