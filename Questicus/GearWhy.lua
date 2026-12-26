-- Questicus "Why this gear": where an item's score comes from, stat by stat, and the lines on item tooltips.
-- User (2026-12-22): "Break down reasoning of stat weight and why it shows the perctage its better".
local Q = Questicus
local L = Q.L
local T = Q.T
local G = Q.Gear
local GW = Q.GearWeights
local Y = {}
Q.GearWhy = Y

local abs, max = math.abs, math.max
local function p1(v) return ("%.1f"):format(v) end
local function signed(v) return ("%+.1f"):format(v) end
local GOOD, BAD = "7fdc7f", "ff8080"
local function hue(v, text) return Q.Color(v >= 0 and GOOD or BAD, text) end

-- the sentences under the table: how the score is worked out, and what was left out of it
function Y.Lines(b)
  local c, out = b.c, {}
  local role = c.role
  local lv = Q.player.level
  out[#out + 1] = L["Every stat is worth some points to your class, role and level. Amount x worth = points; the points added up are the item's score."]
  if c.empty then
    out[#out + 1] = L("Nothing is in that slot now, so all %s points are new.", p1(c.new))
  elseif c.zero then
    out[#out + 1] = L("What you wear there has no stats that count, so all %s points are new.", p1(c.new))
  elseif c.old > 0 then
    out[#out + 1] = L("%s - %s = %s points against what it replaces.", p1(c.new), p1(c.old), signed(c.gain))
  end
  local all = G.TotalWorn(role, c.w)
  if all then out[#out + 1] = L("Everything you wear together: %s points, with this %s.", p1(all), p1(all + c.gain)) end
  for _, r in ipairs(b.rows) do
    if r.cut and r.k == "HIT" and GW.HitCap(Q.player.class, role, lv) > 0 then
      out[#out + 1] = L("Hit from gear counts in full up to %d%% at your level; more than that counts little or nothing.", GW.HitCap(Q.player.class, role, lv))
    elseif r.cut and r.k == "EXP" then
      out[#out + 1] = L("Expertise from gear counts up to %g%% at your level.", GW.ExpCap(lv, role))
    end
  end
  if math.abs(b.light) >= 0.05 then
    out[#out + 1] = L("Armor lighter than your class can wear counts 10%% less: %s points.", signed(b.light))
  end
  local sets, est, mana
  for _, r in ipairs(b.rows) do
    if r.set then sets, est = true, est or r.est end
    if r.cut and (GW.Mana(Q.player.class, role, lv) or { drop = {} }).drop[r.k] then mana = true end
    if r.cut and r.k == "DEF" then out[#out + 1] = L("Defense counts in full up to %d from gear (no more critical hits from raid bosses), half after that.", GW.DefCap(Q.player.class, role, lv) or 0) end
  end
  if mana then out[#out + 1] = L["Your gear has the mana for a 5-minute boss fight already, so more of it counts less than healing and crit."] end
  if sets then out[#out + 1] = est and L["Set bonuses you win or lose are counted; a chance-on-hit bonus with what it gives on average."] or L["Set bonuses you win or lose are counted."] end
  out[#out + 1] = L["Not counted: effects of single items like \"Chance on hit\" or \"Use:\"."]
  out[#out + 1] = G.SourceText(role) .. "."
  return out
end

-- what it replaces: both hands when a two-hander takes their place
function Y.Replaced(c)
  local t = {}
  for _, e in ipairs(c.oldList or {}) do if not e.set then t[#t + 1] = e.it.link or e.it.name end end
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
  local b = G:Breakdown(item, G.LevelFor(item), role, role ~= nil, G.HandOf(tonumber(item) or tonumber(tostring(item):match("item:(%d+)")), type(item) == "string" and item or nil))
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
  win.item.pct:SetText(hue(c.gain, signed(c.gain)))
  fill(win.head, L["Stat"], L["New"], L["Worn"], L["Change"], L["Worth each"], L["Points"])
  local n = 0
  local restPts = b.light
  for _, r in ipairs(b.rows) do
    if r.newPts ~= 0 or r.oldPts ~= 0 then
      if n < ROWS - 1 then                       -- (the last line is for the rest)
        n = n + 1
        fill(win.rows[n], G.RowName(r.k), G.StatText(r.k, r.new), G.StatText(r.k, r.old), G.StatText(r.k, r.dv, true),
          r.set and "" or ("%.2f"):format(r.w) .. (r.cut and "*" or ""), hue(r.pts, signed(r.pts)))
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
-- the item's score for your spec, what it gains, where it stands among the options for its slot, and your other specs (user
-- 2026-12-23: "help users find there upgrades easier when hovering items by displaying the scoring"); Shift: the stats behind it
function Y.TipOn() return not (Q.prefs and Q.prefs.gearTip == false) end
local EQUIP = { [2] = true, [4] = true }
local PAGES = { { "pre", "Before raids" }, { "raid", "Raids" }, { "pvp", "PvP" } }
-- where it stands: "#3 of the options at your level, best 39.9"; at 60: its place in the lists
local function place(it, slot, score, role)
  local GV, GG = Q.GearLevel, Q.GearGuide
  if not slot then return nil end
  if GV.On() then
    local n, top = GV.Rank(slot, score, role, it.id)
    if top <= 0 then return nil end
    return n == 1 and L("Best for %s at your level", L[GG.SLOT_NAMES[slot]]) or L("#%d for %s at your level", n, L[GG.SLOT_NAMES[slot]]), n > 1 and L("best %s", G.Num(top)) or ""
  end
  for _, p in ipairs(PAGES) do
    for i, e in ipairs(GG.List(role, slot, p[1]) or {}) do
      if e[1] == it.id then return L("#%d for %s", i, L[GG.SLOT_NAMES[slot]]), L[p[2]] end
    end
  end
end
local quiet
-- a standing you have to reach before somebody of your side sells it to you (not: the other side's, or a quest's reward)
local function repNeed(id)
  local FM, GG = Q.Farm, Q.GearGuide
  local fac, stand = FM.RepOf(id)
  if not fac or not FM.Yours(fac) or FM.ToGo(fac, stand) <= 0 then return false end
  local g = GG.Item(id)
  for _, s in ipairs(g and g.src or {}) do if (s[1] == "v" or s[1] == "r") and GG.Mine(s) then return true end end
  for _, s in ipairs(Q.Data:ItemSources(id)) do if s.vendor and Q.ProfGuide.Ours(tonumber(s.key:match("%d+")) or 0) then return FM.IsBG(id) == nil end end
  -- (the item itself asks for it)
  local r = Q.Data:Item(id)
  return r ~= nil and (r[13] or 0) == fac and (r[14] or 0) >= 4
end
Y.RepNeed = repNeed
local function shift() return IsShiftKeyDown and IsShiftKeyDown() or false end
-- lines for an item: text, or { left, right }; .hint / .stats: the two texts of the last line, without Shift and with it
function Y.TipLines(link)
  local it = G.ItemInfo(link)
  if not (it and EQUIP[it.class]) then return nil end
  local lv = Q.player.level or 1
  local later = (it.req or 0) > lv
  local role = G:Role()
  local b = G:Breakdown(it.link, max(lv, it.req or 0), role, nil, G.HandOf(it.id, it.link))
  local worn = G.IsWorn(it.id, it.link)
  local out = {}
  if b and (b.c.new > 0 or b.c.gain ~= 0) then
    local c = b.c
    out[1] = { L("Questicus score: %s", L[G.RoleName(role)]), G.Num(c.new) }
    if worn then out[2] = { "  " .. L["You wear it"], "" }
    elseif c.empty then out[2] = { "  " .. L["Nothing worn there yet"], hue(1, G.Num(c.new, true)) }
    elseif abs(c.gain) < 0.05 then out[2] = { "  " .. L["As good as what you wear"], "0" }
    else out[2] = { "  " .. L("You wear: %s", G.Num(c.old)), hue(c.gain, G.Num(c.gain, true)) } end
    if later then out[#out + 1] = { "  " .. Q.Color("ffb060", L("For you from level %d", it.req)), "" } end
    local l, r = place(it, c.slot == 17 and "offhand" or Q.GearLevel.SlotOf(it.loc), c.new, role)
    -- (a set bonus this wins or breaks: always said, it's often what decides)
    if not worn then
      for _, x in ipairs(b.rows) do if x.set and abs(x.pts) >= 0.05 then out[#out + 1] = { "  " .. L(x.pts > 0 and "Set bonus won: %s" or "Set bonus lost: %s", G.RowName(x.k)), hue(x.pts, signed(x.pts)) } end end
    end
    if l and not later then out[#out + 1] = { "  " .. l, r } end
  end
  -- your other specs, when it gains something for them
  if not worn then
    local n = 0
    for _, o in ipairs(G.ROLES[Q.player.class] or {}) do
      if o ~= role and n < 2 then
        local c = G.Compare(it.link, max(lv, it.req or 0), false, o)
        if c and c.gain > 0.05 then
          n = n + 1
          out[#out + 1] = { (#out == 0 and L("Questicus score: %s", L[G.RoleName(o)]) or "  " .. L[G.RoleName(o)]) .. " " .. G.Num(c.new), hue(c.gain, G.Num(c.gain, true)) }
        end
      end
    end
  end
  -- a standing it's sold at that you don't have yet (our own lists say it where they say who sells it)
  if not worn and not quiet and Q.Farm then
    if repNeed(it.id) then out[#out + 1] = Q.Color("ffb060", (#out > 0 and "  " or "") .. L("Needs %s", Q.Farm.RepText(it.id))) end
  end
  if #out == 0 then return nil end
  if b and not worn then
    -- (one line for both: Shift swaps it where it stands)
    local t = {}
    for _, r in ipairs(b.rows) do
      if #t < 6 and abs(r.pts) >= 0.05 then
        t[#t + 1] = "  " .. hue(r.pts, signed(r.pts)) .. "  " .. (r.set and L("Set bonus: %s", G.RowName(r.k)) or ("%s %s x %.2f"):format(G.StatText(r.k, r.dv, true), G.RowName(r.k), r.w))
      end
    end
    if #t > 0 then
      out.hint, out.stats = Q.Color("909090", "  " .. L["Shift: which stats make the difference"]), table.concat(t, "\n")
      out[#out + 1] = shift() and out.stats or out.hint
    end
  end
  return out
end
-- fn builds one of our own tooltips
function Y.Quiet(fn)
  quiet = true
  local ok, e = pcall(fn)
  quiet = false
  if not ok then error(e, 0) end
end
-- Shift pressed or let go while an item's tooltip is up: its last Questicus line changes, nothing else does (user report T-0037: "the tooltip
-- wont update until you mouse away and back"). shown[tip] = { n = the line, hint, stats }
local shown = {}
function Y.Swap(tip)
  local s = shown[tip]
  if not s then return end
  local fs = tip.IsShown and tip:IsShown() and _G[(tip:GetName() or "") .. "TextLeft" .. s.n]
  local text = fs and fs:GetText()
  -- (another tooltip by now)
  if type(text) ~= "string" or Q.Secret(text) or text ~= s.hint and text ~= s.stats then shown[tip] = nil; return end
  local want = shift() and s.stats or s.hint
  if want ~= text then fs:SetText(want); tip:Show() end
end
Q:On("MODIFIER_STATE_CHANGED", function(key)
  if key == "LSHIFT" or key == "RSHIFT" then for tip in pairs(shown) do pcall(Y.Swap, tip) end end
end)
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip, data)
    if Q.off then return end
    if tip ~= GameTooltip and tip ~= ItemRefTooltip then return end
    if not (Q.prefs and Q.player and Y.TipOn()) or (Q.CollectOnly and Q.CollectOnly()) then return end
    -- (never stop the game's own tooltip: anything that goes wrong here only means no line)
    pcall(function()
      local link = data and data.hyperlink
      if link == nil and tip.GetItem then link = select(2, tip:GetItem()) end
      if link == nil or Q.Secret(link) then return end
      shown[tip] = nil
      local lines = Y.TipLines(link) or {}
      for _, l in ipairs(lines) do
        if type(l) == "table" then tip:AddDoubleLine(l[1], l[2], 0.82, 0.76, 0.6, 1, 1, 1) else tip:AddLine(l, 0.82, 0.76, 0.6) end
      end
      if lines.hint then shown[tip] = { n = tip:NumLines(), hint = lines.hint, stats = lines.stats } end
    end)
  end)
end

Q:Command("why", "where an item's score comes from: /qc why [item link]", function(arg)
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
