-- Questicus "Why this gear": where an upgrade's percentage comes from, stat by stat, and the line on item tooltips.
-- User (2026-12-22): "Break down reasoning of stat weight and why it shows the perctage its better".
local Q = Questicus
local L = Q.L
local T = Q.T
local G = Q.Gear
local GW = Q.GearWeights
local Y = {}
Q.GearWhy = Y

local function p1(v) return ("%.1f"):format(v) end
local function signed(v) return ("%+.1f"):format(v) end
local function pctText(v) return ("%+d%%"):format(v >= 0 and math.floor(v + 0.5) or math.ceil(v - 0.5)) end
local GOOD, BAD = "7fdc7f", "ff8080"
local function hue(v, text) return Q.Color(v >= 0 and GOOD or BAD, text) end

-- the sentences under the table: how the percentage is worked out, and what was left out of it
function Y.Lines(b)
  local c, out = b.c, {}
  local role = c.role
  local lv = Q.player.level
  out[#out + 1] = L["Every stat is worth some points to your class, role and level. Amount x worth = points; the points added up are the item's score."]
  if c.empty then
    out[#out + 1] = L("Nothing is in that slot now, so all %s points are new (shown as +100%%).", p1(c.new))
  elseif c.zero then
    out[#out + 1] = L("What you wear there has no stats that count, so all %s points are new (shown as +100%%).", p1(c.new))
  elseif c.old > 0 then
    out[#out + 1] = L("(%s - %s) / %s = %s against what it replaces.", p1(c.new), p1(c.old), p1(c.old), pctText(c.pct))
  end
  if c.whole then
    out[#out + 1] = L("Everything you wear together changes by %+.1f%% - a big percentage on one weak item can be a small step overall.", c.whole)
  end
  for _, r in ipairs(b.rows) do
    if r.cut and r.k == "HIT" and GW.HitCap(Q.player.class, role, lv) > 0 then
      out[#out + 1] = L("Hit from gear counts in full up to %d%% at your level; more than that counts little or nothing.", GW.HitCap(Q.player.class, role, lv))
    elseif r.cut and r.k == "EXP" then
      out[#out + 1] = L("Expertise from gear counts up to %g%% at your level.", GW.ExpCap(lv))
    end
  end
  if math.abs(b.light) >= 0.05 then
    out[#out + 1] = L("Armor lighter than your class can wear counts 10%% less: %s points.", signed(b.light))
  end
  out[#out + 1] = L["Not counted: item sets, and effects like \"Chance on hit\" or \"Use:\"."]
  out[#out + 1] = G.SourceText(role) .. "."
  return out
end

-- what it replaces: both hands when a two-hander takes their place
function Y.Replaced(c)
  local t = {}
  for _, e in ipairs(c.oldList or {}) do t[#t + 1] = e.it.link or e.it.name end
  return #t > 0 and table.concat(t, " + ") or c.replaced or "?"
end

-- ------------------------------------------------------------------ the window
local win
local COLS = { { 0, 126, "LEFT" }, { 126, 56, "RIGHT" }, { 182, 56, "RIGHT" }, { 238, 60, "RIGHT" }, { 298, 60, "RIGHT" }, { 358, 58, "RIGHT" } }
local ROWS, W = 12, 440
local function line(parent, size, col)
  local r = CreateFrame("Frame", nil, parent)
  r:SetSize(416, 16)
  r.c = {}
  for i, k in ipairs(COLS) do
    local t = T.Text(r, size or 11, col)
    t:SetPoint("LEFT", k[1], 0)
    t:SetWidth(k[2])
    t:SetJustifyH(k[3])
    t:SetWordWrap(false)
    r.c[i] = t
  end
  return r
end
local function fill(r, ...)
  for i = 1, #COLS do r.c[i]:SetText((select(i, ...)) or "") end
  r:Show()
end
local function build()
  win = T.Window("QuesticusGearWhy", W, 420, "Why this gear", nil)
  win:SetFrameStrata("DIALOG")
  win.item = CreateFrame("Button", nil, win)
  win.item:SetPoint("TOPLEFT", 12, -32)
  win.item:SetSize(416, 30)
  win.item.icon = win.item:CreateTexture(nil, "ARTWORK")
  win.item.icon:SetSize(28, 28)
  win.item.icon:SetPoint("LEFT")
  win.item.name = T.Text(win.item, 13)
  win.item.name:SetPoint("TOPLEFT", 36, 0)
  win.item.name:SetWidth(300)
  win.item.name:SetJustifyH("LEFT")
  win.item.name:SetWordWrap(false)
  win.item.vs = T.Text(win.item, 11, T.c.dim)
  win.item.vs:SetPoint("TOPLEFT", 36, -16)
  win.item.vs:SetWidth(300)
  win.item.vs:SetJustifyH("LEFT")
  win.item.vs:SetWordWrap(false)
  win.item.pct = T.Text(win.item, 18, T.c.good)
  win.item.pct:SetPoint("RIGHT")
  win.item:SetScript("OnEnter", function(s)
    if not win.link then return end
    GameTooltip:SetOwner(s, "ANCHOR_LEFT")
    GameTooltip:SetHyperlink(win.link)
    GameTooltip:Show()
  end)
  win.item:SetScript("OnLeave", function() GameTooltip:Hide() end)
  win.head = line(win, 10, T.c.dim)
  win.head:SetPoint("TOPLEFT", 12, -70)
  win.rows = {}
  for i = 1, ROWS do
    win.rows[i] = line(win)
    win.rows[i]:SetPoint("TOPLEFT", 12, -70 - i * 17)
  end
  win.sum = line(win, 12, T.c.gold)
  win.note = T.Text(win, 11, T.c.text)
  win.note:SetWidth(416)
  win.note:SetJustifyH("LEFT")
  win.weights = T.Button(win, L["Change the weights"], 150, 22)
  win.weights:SetPoint("BOTTOMRIGHT", -12, 10)
  win.weights:SetScript("OnClick", function() win:Hide(); Q:ShowOptions("Stat weights") end)
end

-- (role: another one than yours - the gear guide)
function Y:Show(item, role)
  if not item then return end
  local b = G:Breakdown(item, G.LevelFor(item), role, role ~= nil)
  if b == nil then
    -- (the game is still fetching the item: once more in a moment, not for ever)
    Y.tries = (Y.tries or 0) + 1
    if Y.tries <= 5 then Q.After(0.6, function() Y:Show(item, role) end) else Y.tries = nil; Q:Print(L["The game hasn't loaded that item yet - try again in a moment."]) end
    return
  end
  Y.tries = nil
  if b == false then Q:Print(L["You can't use that item, or you turned it down (/qc gear)."]) return end
  if not win then build() end
  local c = b.c
  win.link = c.it.link
  win.item.icon:SetTexture((C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(c.it.id)) or 134400)
  win.item.name:SetText(c.it.link or c.it.name)
  win.item.vs:SetText(c.empty and L["the slot is empty"] or L("instead of %s", Y.Replaced(c)))
  win.item.pct:SetText(hue(c.gain, c.empty and "+100%" or pctText(c.pct)))
  fill(win.head, L["Stat"], L["New"], L["Worn"], L["Change"], L["Worth each"], L["Points"])
  local n = 0
  local restPts = b.light
  for _, r in ipairs(b.rows) do
    if r.newPts ~= 0 or r.oldPts ~= 0 then
      if n < ROWS - 1 then                       -- (the last line is for the rest)
        n = n + 1
        fill(win.rows[n], L[G.STAT_NAMES[r.k] or r.k], G.StatText(r.k, r.new), G.StatText(r.k, r.old), G.StatText(r.k, r.dv, true),
          ("%.2f"):format(r.w) .. (r.cut and "*" or ""), hue(r.pts, signed(r.pts)))
      else restPts = restPts + r.pts end
    end
  end
  if math.abs(restPts) >= 0.05 then
    n = n + 1
    fill(win.rows[n], L["Lighter armor / other"], "", "", "", "", hue(restPts, signed(restPts)))
  end
  for i = n + 1, ROWS do win.rows[i]:Hide() end
  win.sum:ClearAllPoints()
  win.sum:SetPoint("TOPLEFT", 12, -70 - (n + 1) * 17 - 4)
  fill(win.sum, L["Score"], p1(c.new), p1(c.old), "", "", hue(c.gain, signed(c.gain)))
  win.note:ClearAllPoints()
  win.note:SetPoint("TOPLEFT", 12, -70 - (n + 2) * 17 - 14)
  win.note:SetText(table.concat(Y.Lines(b), "\n\n"))
  win:Show()
  win:SetHeight(70 + (n + 2) * 17 + 14 + (win.note:GetStringHeight() or 180) + 46)
end

-- ------------------------------------------------------------------ item tooltips
-- one line with the percentage; Shift: the stats behind it. Off by itself when another gear addon already writes one
-- there (two different numbers would only confuse), until you choose
local OTHERS = { "ForeverLevelingBiS", "Pawn", "OneGear", "SimGearForever", "PoleSimGear", "StatPriority", "ForeverGear" }
function Y.TipOn()
  local v = Q.prefs and Q.prefs.gearTip
  if v ~= nil then return v and true or false end
  if Y.other == nil then
    local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    Y.other = false
    for _, a in ipairs(OTHERS) do if loaded and loaded(a) then Y.other = true end end
  end
  return not Y.other
end
local EQUIP = { [2] = true, [4] = true }
function Y.TipLines(link)
  local it = G.ItemInfo(link)
  if not (it and EQUIP[it.class]) then return nil end
  local b = G:Breakdown(it.link)
  if not b then return nil end
  local c = b.c
  -- (an item you're wearing: nothing to compare)
  if G.IsWorn(it.id, it.link) then return nil end
  local out = {}
  if c.empty then out[1] = L("Questicus: %s points for an empty slot", p1(c.new))
  elseif math.abs(c.pct) < 0.5 then out[1] = L["Questicus: about the same as what you wear"]
  else out[1] = L("Questicus: %s", hue(c.gain, pctText(c.pct))) end
  if IsShiftKeyDown and IsShiftKeyDown() then
    local n = 0
    for _, r in ipairs(b.rows) do
      if n < 6 and math.abs(r.pts) >= 0.05 then
        n = n + 1
        out[#out + 1] = ("  %s %s x %.2f = %s"):format(G.StatText(r.k, r.dv, true), L[G.STAT_NAMES[r.k] or r.k], r.w, hue(r.pts, signed(r.pts)))
      end
    end
    out[#out + 1] = "  " .. L("Score %s, worn %s", p1(c.new), p1(c.old))
  elseif not c.empty then
    out[1] = out[1] .. "  " .. Q.Color("909090", L["(Shift: why)"])
  end
  return out
end
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip, data)
    if tip ~= GameTooltip and tip ~= ItemRefTooltip then return end
    if not (Q.prefs and Q.player and Y.TipOn()) or (Q.CollectOnly and Q.CollectOnly()) then return end
    -- (never stop the game's own tooltip: anything that goes wrong here only means no line)
    pcall(function()
      local link = data and data.hyperlink
      if link == nil and tip.GetItem then link = select(2, tip:GetItem()) end
      if link == nil or Q.Secret(link) then return end
      for _, l in ipairs(Y.TipLines(link) or {}) do tip:AddLine(l, 0.82, 0.76, 0.6) end
    end)
  end)
end

Q:Command("why", "where an upgrade's percentage comes from: /qc why [item link]", function(arg)
  local link = arg and arg:match("|c.-|h%[.-%]|h|r") or arg and arg:match("item:[%-%d:]+")
  if not link then
    for _, s in ipairs(Q.Planner.steps or {}) do
      if s.upgrade and s.upgrade.item then link = s.upgrade.item; break end
      if s.type == "buy" and s.item then link = s.item; break end
    end
  end
  if not link then Q:Print(L["No upgrade on your route now - give it an item: /qc why, then Shift-click one."]) return end
  Y:Show(link)
end)
