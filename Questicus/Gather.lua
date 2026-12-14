-- Questicus: "Gather herbs and ore along the way" (request R-2 from the EverArrow chat; user: "Questicus has an
-- option to path you through herbs and ores along the way while questing ... add node filter button that appears
-- only when that option is selected on the questicus route planner next to pause button").
-- Questicus owns the setting (Options > Questing > Route, per character) and the node filter window; EverArrow
-- does the leading: EverArrow:SetGathering{ on, detour, kinds = { herb, ore }, nodes, source = "Questicus" }.
-- Nodes come from ForeverDB `gnode` (k "h" herb / "m" ore, sk = skill, i = items it gives); the window has one
-- row per node name (several objects share a name), only the ones your Herbalism / Mining can gather.
-- Q.prefs.gather = on / off; Q.prefs.gatherSet = { detour = yards, herb = bool, ore = bool, off = { [name] = true } }
local Q = Questicus
local L = Q.L
local T = Q.T
local D = Q.Data
local GA = {}
Q.Gather = GA

local SKILL = { h = 182, m = 186 }                 -- Herbalism, Mining
local KIND = { h = "herb", m = "ore" }
local DEFAULT_ICON = { h = "Interface\\Icons\\INV_Misc_Herb_01", m = "Interface\\Icons\\INV_Ore_Copper_01" }

function GA.Set()
  local s = Q.prefs and Q.prefs.gatherSet
  if type(s) ~= "table" then
    s = { detour = 40, herb = true, ore = true, off = {} }
    if Q.prefs then Q.prefs.gatherSet = s end
  end
  if type(s.off) ~= "table" then s.off = {} end
  s.detour = math.max(10, math.min(150, tonumber(s.detour) or 40))
  if s.herb == nil then s.herb = true end
  if s.ore == nil then s.ore = true end
  return s
end
function GA.On() return Q.prefs and Q.prefs.gather == true or false end
-- EverArrow can do it (r61+)
function GA.Can() return EverArrow ~= nil and type(EverArrow.SetGathering) == "function" end

-- every herb / ore node by name: { [k] = { { name (English, the saved key), label (the client's), ids, sk, items }, ... } }
-- sorted by skill. Left out: objects with no known spawns, quest objects (skill 0 - Serpentbloom, Doom Weed ...)
-- and ForeverDB's test objects. Several objects share a name; one with no skill of its own (ForeverDB has many
-- such twins) takes its name's skill - so a level 1 herbalist isn't sent to a Black Lotus twin.
local groups
local JUNK = { ["Herb Node Point Check"] = true, ["Mining Node Point Check"] = true, ["I Should not be here B"] = true }
local function nodeName(id)
  local o = D.db and D.db.obj and D.db.obj[id]
  return type(o) == "table" and type(o[1]) == "string" and o[1] or nil
end
local function itemIcon(items)
  for _, it in ipairs(type(items) == "table" and items or {}) do
    local icon
    if C_Item and C_Item.GetItemIconByID then local ok, v = pcall(C_Item.GetItemIconByID, it); icon = ok and v or nil end
    if not icon and GetItemIcon then local ok, v = pcall(GetItemIcon, it); icon = ok and v or nil end
    if icon then return icon end
  end
end
function GA.Groups()
  if groups then return groups end
  groups = { h = {}, m = {} }
  local byName = { h = {}, m = {} }
  for id, e in pairs(D.db and D.db.gnode or {}) do
    local k = type(e) == "table" and e.k
    local name = type(id) == "number" and nodeName(id)
    if byName[k] and name and not JUNK[name] and e.sk ~= 0 and type(e.z) == "table" and next(e.z) then
      local g = byName[k][name]
      if not g then
        g = { name = name, ids = {}, own = {}, items = {} }
        byName[k][name] = g
        groups[k][#groups[k] + 1] = g
      end
      g.ids[#g.ids + 1] = id
      g.own[id] = type(e.sk) == "number" and e.sk or nil
      -- (the name's skill: the one most of its objects have - Tin Vein has one odd object at 1, five at 65)
      if g.own[id] then g.count = g.count or {}; g.count[e.sk] = (g.count[e.sk] or 0) + 1 end
      for _, it in ipairs(type(e.i) == "table" and e.i or {}) do g.items[#g.items + 1] = it end
    end
  end
  for _, k in ipairs({ "h", "m" }) do
    for _, g in ipairs(groups[k]) do
      local best, bn
      for sk, c in pairs(g.count or {}) do
        if not bn or c > bn or (c == bn and sk > best) then best, bn = sk, c end
      end
      g.sk, g.count = best, nil
      table.sort(g.ids)
      for _, id in ipairs(g.ids) do
        local n = D.LocalName and D:LocalName("o" .. id)
        if n then g.label = n break end
      end
      g.label = g.label or g.name
    end
    table.sort(groups[k], function(a, b)
      local sa, sb = a.sk or 9999, b.sk or 9999
      if sa ~= sb then return sa < sb end
      return a.label < b.label
    end)
  end
  return groups
end
-- an object's skill: its own, else its name's (nil: nobody knows - EverArrow's rule then, 1)
local function skillOf(g, id) return g.own[id] or g.sk or 1 end
-- your Herbalism / Mining rank: nil when not learned, false when this client can't tell (no profession API -
-- EverArrow's own skill check stands then). No profession at all reads as not learned (the game reports them
-- by the time you can open the window; SKILL_LINES_CHANGED brings the rest).
function GA.Rank(k)
  local have = Q.Quests and Q.Quests.Skills and Q.Quests.Skills()
  if have then return have[SKILL[k]] end
  if GetProfessions or (GetNumSkillLines and GetSkillLineInfo) then return nil end
  return false
end
-- the names of a kind you can gather now
function GA.Gatherable(k)
  local out, rank = {}, GA.Rank(k)
  if rank == nil then return out end
  for _, g in ipairs(GA.Groups()[k] or {}) do
    if rank == false or (g.sk or 1) <= rank then out[#out + 1] = g end
  end
  return out
end

-- what EverArrow gets: always the list of objects to go to - ticked names, objects your skill gathers (by their
-- name's skill where ForeverDB has none of their own; while the game hasn't told your skill yet, EverArrow's own
-- skill check stands). A kind with nothing to go to is sent off: EverArrow reads an empty list as "every node".
function GA.Nodes()
  local s = GA.Set()
  local nodes, any = {}, { h = false, m = false }
  for _, k in ipairs({ "h", "m" }) do
    local rank = GA.Rank(k)
    if rank ~= nil then
      for _, g in ipairs(GA.Groups()[k] or {}) do
        if not s.off[g.name] then
          for _, id in ipairs(g.ids) do
            if rank == false or skillOf(g, id) <= rank then nodes[id] = true; any[k] = true end
          end
        end
      end
    end
  end
  return nodes, any
end
local lastSig
function GA.Push(force)
  if not GA.Can() then return false end
  local s = GA.Set()
  if not GA.On() then
    -- (off: nothing to build - just tell EverArrow)
    if lastSig == "off" and not force then return true end
    local ok = pcall(EverArrow.SetGathering, EverArrow, { on = false, source = "Questicus" })
    lastSig = ok and "off" or nil
    return ok
  end
  local nodes, any = GA.Nodes()
  local kinds = { herb = s.herb ~= false and any.h, ore = s.ore ~= false and any.m }
  -- (the same as last time - a weapon skill-up, say: nothing to send)
  local ids = {}
  for id in pairs(nodes) do ids[#ids + 1] = id end
  table.sort(ids)
  local sig = table.concat(ids, ",") .. "|" .. s.detour .. "|" .. tostring(kinds.herb) .. tostring(kinds.ore)
  if sig == lastSig and not force then return true end
  local ok = pcall(EverArrow.SetGathering, EverArrow, { on = GA.On(), detour = s.detour, kinds = kinds,
    nodes = nodes, source = "Questicus" })
  lastSig = ok and sig or nil
  return ok
end
function GA.SetOn(v)
  if not Q.prefs then return end
  Q.prefs.gather = v and true or false
  GA.Push(true)
  if v and not GA.Can() then Q:Print(L["Gathering along the way needs EverArrow 0.6.41 or newer."]) end
  if not v and GA.win then GA.win:Hide() end
  if Q.Guide and Q.Guide.Refresh then Q.Guide:Refresh() end
end
Q:On("PLAYER_LOGIN", function()
  GA.Push(true)
  -- (the game may not have reported your professions yet)
  Q.After(5, function() GA.Push() end)
end)
-- (a skill-up or a profession learned: what you can gather changes - Quests.lua's handler has reset its cache)
Q:On("SKILL_LINES_CHANGED", function()
  Q.Throttle("gatherSkill", 0.5, function()
    if GA.On() then GA.Push() end
    if GA.win and GA.win:IsShown() then GA.Refresh() end
  end)
end)

-- ------------------------------------------------------------------ the node filter window
local W, ROW = 340, 22
local rows = {}
local function changed()
  GA.Push(true)   -- (a choice the player made: always sent)
  GA.Refresh()
end
local function setAll(k, on)
  local s = GA.Set()
  for _, g in ipairs(GA.Groups()[k] or {}) do s.off[g.name] = (not on) or nil end
  changed()
end
-- a small button sized to its (translated) label
local function smallButton(parent, text)
  local b = T.Button(parent, L[text], 40, 18)
  local tw = b.label and b.label.GetStringWidth and b.label:GetStringWidth() or 0
  b:SetWidth(math.max(40, (tw or 0) + 14))
  return b
end

local function row(i)
  local r = rows[i]
  if r then return r end
  r = CreateFrame("Button", nil, GA.win.body)
  r:SetHeight(ROW)
  r.box = CreateFrame("Frame", nil, r)
  r.box:SetSize(14, 14); r.box:SetPoint("LEFT", 6, 0)
  T.RFill(r.box, { T.c.bg[1] * 0.6, T.c.bg[2] * 0.6, T.c.bg[3] * 0.6, 1 }, 4)
  T.Border(r.box, T.c.line, 4)
  r.tick = T.RFill(r.box, T.c.accent, 3, "OVERLAY", 0, 3)
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(18, 18); r.icon:SetPoint("LEFT", r.box, "RIGHT", 8, 0)
  r.name = T.Text(r, 12)
  r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
  r.sk = T.Text(r, 11, T.c.dim)
  r.sk:SetPoint("RIGHT", -8, 0)
  r.head = T.Text(r, 13, T.c.accent)
  r.head:SetPoint("LEFT", 6, 0)
  r:SetScript("OnClick", function(self)
    if self.g then
      local s = GA.Set()
      s.off[self.g.name] = (not s.off[self.g.name]) or nil
      changed()
    end
  end)
  rows[i] = r
  return r
end

function GA.Refresh()
  local win = GA.win
  if not win then return end
  local s = GA.Set()
  win.herb:Refresh(); win.ore:Refresh()
  if win.slider and win.slider.Refresh then win.slider.Refresh() end
  for _, b in pairs(win.groupButtons) do b:Hide() end
  local y, n = 0, 0
  local function line(kind, text, k)
    n = n + 1
    local r = row(n)
    r.g = nil
    r.box:Hide(); r.icon:Hide(); r.name:SetText(""); r.sk:SetText("")
    r.head:SetText(text); r.head:SetTextColor(unpack(kind == "note" and T.c.dim or T.c.accent))
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -y); r:SetPoint("RIGHT", 0, 0); r:Show()
    if kind == "head" and k then
      -- All / None on the group's own heading row
      local none, all = win.groupButtons[k .. "none"], win.groupButtons[k .. "all"]
      none:ClearAllPoints(); none:SetPoint("RIGHT", r, "RIGHT", -6, 0); none:Show()
      all:ClearAllPoints(); all:SetPoint("RIGHT", none, "LEFT", -4, 0); all:Show()
    end
    y = y + ROW
  end
  for _, k in ipairs({ "h", "m" }) do
    local kindOn = s[KIND[k]] ~= false
    local list = GA.Gatherable(k)
    line("head", k == "h" and L["Herbs"] or L["Ore"], #list > 0 and k or nil)
    local rank = GA.Rank(k)
    if rank == nil then
      line("note", k == "h" and L["Learn Herbalism to gather herbs."] or L["Learn Mining to gather ore."])
    elseif #list == 0 then
      line("note", L["Nothing your skill can gather yet."])
    end
    for _, g in ipairs(list) do
      n = n + 1
      local r = row(n)
      r.g = g
      r.head:SetText("")
      r.box:Show(); r.icon:Show()
      r.tick:SetShown(not s.off[g.name])
      r.icon:SetTexture(itemIcon(g.items) or DEFAULT_ICON[k])
      r.name:SetText(g.label or g.name)
      local on = kindOn and not s.off[g.name]
      r.name:SetTextColor(unpack(on and T.c.text or T.c.dim))
      r.sk:SetText(g.sk and tostring(g.sk) or "")
      r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -y); r:SetPoint("RIGHT", 0, 0); r:Show()
      y = y + ROW
    end
    y = y + 8
  end
  for i = n + 1, #rows do rows[i]:Hide(); rows[i].g = nil end
  win.body:SetHeight(math.max(1, y))
  -- (a shorter list than before: don't stay scrolled past its end)
  local max = math.max(0, y - (win.scroll:GetHeight() or 0))
  if (win.scroll:GetVerticalScroll() or 0) > max then win.scroll:SetVerticalScroll(max) end
end

function GA.ShowFilter()
  if GA.win and GA.win:IsShown() then GA.win:Hide() return GA.win end   -- (Nodes again closes it)
  if not GA.win then
    if Q.db then Q.db.gatherWin = type(Q.db.gatherWin) == "table" and Q.db.gatherWin or {} end
    local win = T.Window("QuesticusGatherNodes", W, 520, L["Herb and ore nodes"], Q.db and Q.db.gatherWin)
    GA.win = win
    if UISpecialFrames then table.insert(UISpecialFrames, "QuesticusGatherNodes") end
    win.note = T.Text(win, 11, T.c.dim)
    win.note:SetPoint("TOPLEFT", 14, -32)
    win.note:SetPoint("RIGHT", -14, 0)
    win.note:SetJustifyH("LEFT")
    win.note:SetText(L["The way veers to the ticked nodes near your path. Only what your skill can gather is listed."])
    local s = GA.Set
    win.herb = T.Check(win, "Herbs", function() return s().herb ~= false end, function(v) s().herb = v; changed() end,
      "Herb spots near the way. Off: no herbs at all.")
    win.herb:SetPoint("TOPLEFT", 14, -62); win.herb:SetWidth(140)
    win.ore = T.Check(win, "Ore", function() return s().ore ~= false end, function(v) s().ore = v; changed() end,
      "Ore spots near the way. Off: no ore at all.")
    win.ore:SetPoint("TOPLEFT", 170, -62); win.ore:SetWidth(140)
    win.dlabel = T.Text(win, 11, T.c.dim)
    win.dlabel:SetPoint("TOPLEFT", 14, -90)
    win.dlabel:SetText(L["How far the way may veer"])
    win.slider = T.Slider(win, 10, 150, 5, function() return s().detour end, function(v)
      s().detour = math.floor(v + 0.5)
      Q.Throttle("gatherPush", 0.3, function() GA.Push() end)
    end, function(v) return L("%d yd", math.floor(v + 0.5)) end, 200)
    win.slider:SetPoint("TOPLEFT", 14, -106)
    win.scroll = CreateFrame("ScrollFrame", nil, win)
    win.scroll:SetPoint("TOPLEFT", 8, -136)
    win.scroll:SetPoint("BOTTOMRIGHT", -8, 12)
    win.body = CreateFrame("Frame", nil, win.scroll)
    win.body:SetSize(W - 16, 1)
    win.scroll:SetScrollChild(win.body)
    if win.scroll.EnableMouseWheel then win.scroll:EnableMouseWheel(true) end
    win.scroll:SetScript("OnMouseWheel", function(self, d)
      local max = math.max(0, (win.body:GetHeight() or 0) - (self:GetHeight() or 0))
      self:SetVerticalScroll(math.max(0, math.min(max, (self:GetVerticalScroll() or 0) - d * 44)))
    end)
    win.groupButtons = {}
    for _, k in ipairs({ "h", "m" }) do
      local all = smallButton(win.body, "All")
      all:SetScript("OnClick", function() setAll(k, true) end)
      local none = smallButton(win.body, "None")
      none:SetScript("OnClick", function() setAll(k, false) end)
      all:SetFrameLevel((win.body:GetFrameLevel() or 1) + 5); none:SetFrameLevel((win.body:GetFrameLevel() or 1) + 5)
      all:Hide(); none:Hide()
      win.groupButtons[k .. "all"], win.groupButtons[k .. "none"] = all, none
    end
  end
  if Q.Bosses then Q.Bosses.Front(GA.win) else GA.win:Show() end
  GA.Refresh()
  return GA.win
end
