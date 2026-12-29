-- Questicus' boss window: inside a dungeon the guide's window is the run - time, gold and XP, the bosses' heads with the dead ticked off, the
-- boss you're on with what he drops, what makes him come, and the next steps (user 2026-12-23: the boss bar and the boss card "are kinda tacky and
-- annouying to use, maybe build the boss tracker into the route window somehow with all the info still").
-- Three sizes ("a button that says Size with a drop down"): small = one line, normal, large = every boss. It lies over the guide's window: the same
-- place, scale and close button; outside the dungeon the guide is back. What leads you is Run.lua, the pictures and loot Bosses.lua, the clock Runs.lua,
-- the whole of a boss is in the big window (HubPages.lua). EverArrow's dungeon map goes with it: a boss you click here is shown there, one you pick
-- there leads here too.
local Q = Questicus
local L = Q.L
local T, D, QS, P = Q.T, Q.Data, Q.Quests, Q.Planner
local RG, BT = Q.RunGuide, Q.Bosses
local RW = {}
Q.RunWindow = RW
local floor, max, min, ceil = math.floor, math.max, math.min, math.ceil

local BLUE, RED, GREEN, XP = { 0.38, 0.66, 1 }, { 1, 0.38, 0.32 }, { 0.25, 1, 0.35 }, { 0.72, 0.52, 1 }
RW.BLUE, RW.RED, RW.GREEN = BLUE, RED, GREEN
local CROSS, TICK = "Interface\\RaidFrame\\ReadyCheck-NotReady", "Interface\\RaidFrame\\ReadyCheck-Ready"
local DOWN = " |T" .. Q.MEDIA .. "up:9:9:0:0:64:64:0:64:64:0|t"
local QUEST = "Interface\\GossipFrame\\AvailableQuestIcon"

-- ------------------------------------------------------------------ when it's there, which size
RW.SIZES = { { "small", "Small" }, { "normal", "Normal" }, { "large", "Large" } }
function RW.Cfg()
  local g = Q.db.runWin
  if type(g) ~= "table" then g = { size = Q.db.bossLow and "small" or "normal" }; Q.db.runWin = g end
  return g
end
function RW.Size() local s = RW.Cfg().size; return (s == "small" or s == "large") and s or "normal" end
-- how solid it is (user 2026-12-23: "the menu needs to be more transparent"): its own setting, whatever the other windows have
function RW.Alpha() local a = tonumber(RW.Cfg().alpha) or 0.7; return max(0.2, min(1, a)) end
-- the guide's window as see-through as this one while it is the dungeon's; back to its own after
local function glass(frame, on)
  local a = on and RW.Alpha() or 0.97 * (T.alpha or 1)
  if frame.bg then frame.bg:SetVertexColor(T.c.bg[1], T.c.bg[2], T.c.bg[3], a) end
  -- (its shadow lies behind all of it: it would make the glass dark)
  if frame.shadow then frame.shadow:SetAlpha(on and max(0, (a - 0.8) * 5) or 1) end
end
-- the width (and for the large window the height) you gave it by its corner, for each size
local LEAST = { small = 360, normal = 290, large = 290 }
function RW.Width(size) size = size or RW.Size(); local w = RW.Cfg()[size .. "W"]; return type(w) == "number" and max(LEAST[size], min(800, w)) or RW.W[size] end
function RW.Resized(w, h)
  local g, size = RW.Cfg(), RW.Size()
  g[size .. "W"] = floor(max(LEAST[size], min(800, w)) + 0.5)
  if size ~= "small" then g[size .. "H"] = floor(max(200, h) + 0.5) end
  RW.top = 0
end
function RW.ResetSize() local g, size = RW.Cfg(), RW.Size(); g[size .. "W"], g[size .. "H"] = nil, nil; RW.top = 0; RW.Draw() end
function RW.SetSize(s) RW.Cfg().size = s; RW.open, RW.top = nil, 0; Q.Guide:Refresh() end
-- the window is the run's now (the run guide leads, or it is switched off and this only keeps the bosses)
function RW.On()
  if Q.db.bossTracker == false or not (RG.inst and Q.char and Q.char.surveyDone and Q.prefs and D:Ready()) then return false end
  if not RG.On() then
    if Q.prefs.runGuide ~= false or P.Paused() or Q.char.gmode or Q.CollectOnly and Q.CollectOnly() then return false end
    local n = Q.char.runNotes
    if type(n) == "table" and n.inst == RG.inst and n.left then return false end
  end
  for _, b in ipairs((RG.Part()).stops) do if b.kind == "boss" then return true end end
  return false
end
function RW.Small() return RW.shown == true and RW.Size() == "small" end

-- ------------------------------------------------------------------ what a boss drops for you
local lootCache = {}
function RW.Forget() wipe(lootCache) end
-- the few that matter: what's better than yours first, then his own loot, and the item a quest of yours wants last
-- -> { { id, chance, q, up, gain, quest }, ... }, how many there are in all
function RW.Loot(b, most)
  local nid = b.nid
  local key = nid or b.name
  local l = lootCache[key]
  if not l then
    l = { ups = {}, own = {}, quest = {}, all = 0 }
    local ups, chance = nid and RG.Worth(nid) or { up = {} }, {}
    for _, d in ipairs(nid and BT.NpcDrops(nid) or {}) do chance[d[1]] = d[2] end
    local has = {}
    for _, u in ipairs(ups.up) do
      has[u.item] = true
      l.ups[#l.ups + 1] = { id = u.item, chance = chance[u.item], up = true, gain = u.gain }
    end
    local list = BT:Loot(b)
    l.all = #list
    for _, it in ipairs(list) do
      if it.quest and QS.log[it.quest] and not QS.log[it.quest].complete then l.quest[#l.quest + 1] = { id = it.id, chance = it.chance, quest = it.quest }
      elseif it.cat == "boss" and not has[it.id] then l.own[#l.own + 1] = { id = it.id, chance = it.chance } end
    end
    -- (asked again while the game still loads what you'd compare)
    if not ups.pending then lootCache[key] = l end
  end
  local out = {}
  local room = most - min(#l.quest, 1)
  for _, x in ipairs(l.ups) do if #out < room then out[#out + 1] = x end end
  for _, x in ipairs(l.own) do if #out < room then out[#out + 1] = x end end
  for _, x in ipairs(l.quest) do if #out < most then out[#out + 1] = x end end
  return out, l
end
-- a row of loot icons from x; returns where it ends
local function lootIcons(c, x, y, s, list, o)
  for _, it in ipairs(list) do
    local _, icon, q = T.Kit.ItemLook(it.id)
    c:Card(x, y, s, s, { flat = true, item = it.id, tip = { it.chance and L("Drops: %s", BT.Percent(it.chance)) or false, it.up and L["Better than what you wear"] or false,
      it.quest and L("For your quest %s", RW.Title(it.quest)) or false } })
    c:Icon(x + 1, y + 1, s - 2, icon, it.quest and "gold" or q)
    if it.up then local a = floor(s * 0.42); c:Icon(x + s - a + 2, y - 2, a, Q.MEDIA .. "up", nil, { color = GREEN, sub = 2 }) end
    if it.quest then local a = floor(s * 0.45); c:Icon(x - 2, y - 2, a, QUEST, nil, { sub = 2 }) end
    if o and o.pct then c:Text(x - 4, y + s + 3, s + 8, BT.Percent(it.chance), 11, "dim", { center = true }) end
    x = x + s + (o and o.gap or 3)
  end
  return x
end
RW.LootIcons = lootIcons
function RW.Title(id) local i = QS:Info(id); return i and i.title or QS.log[id] and QS.log[id].title or (D:Quest(id) or {})[1] or "?" end

-- ------------------------------------------------------------------ what makes him come
-- a picture and text for one thing he needs: name, icon, colour, where it comes from
function RW.Need(n)
  local name, icon, q = T.Kit.ItemLook(n.id)
  local s = RG.Source(n.need)
  local from
  if s.quest then from = s.name and L("from the quest %s", RW.Title(s.quest)) or nil
  elseif s.key and s.key:sub(1, 1) == "o" then from = s.x and L["lies around in this dungeon"] or s.name
  elseif s.name then from = s.name .. (s.chance and ", " .. BT.Percent(s.chance) or "") end
  local have
  if n.ok then have = n.who == "you" and L["in your bags"] or L("%s has it", n.who or "?")
  elseif n.n > 1 then have = L("%d of %d", n.have, n.n)
  else have = L["missing"] end
  return { name = name, icon = icon, q = q, from = from, have = have, ok = n.ok, src = s }
end
-- the mark at the foot of a head: colour, is it a lock
local function markOf(e)
  if e.state == "dead" then return nil end
  if e.state == "missing" then return RED, true end
  if #e.chk.needs > 0 then return GREEN end
  if e.b.spec.call then return BLUE end
end
RW.Mark = markOf
local function ringOf(e, sel)
  if sel then return "accent" end
  if e.state == "next" then return "gold" end
  if e.state == "missing" then return RED end
  return e.state == "dead" and { 0.34, 0.34, 0.34 } or { 0.6, 0.5, 0.38 }
end
-- the short word on the right of his name
local function stateText(e)
  local s = e.state
  if s == "dead" then return e.t and L("killed at %s", Q.Runs.Clock(e.t)) or L["killed"], "good" end
  if s == "missing" then
    if e.chk.quest and not e.chk.quest.who then return L["needs a quest"], RED end
    local n = 0
    for _, x in ipairs(e.chk.needs) do if not x.ok then n = n + 1 end end
    return n == 1 and L["1 thing missing"] or L("%d things missing", n), RED
  end
  if #e.chk.needs > 0 then return L["ready"], GREEN end
  if s == "next" then return L["next"], "accent" end
  if s == "skipped" then return L["skipped"], "dim" end
  if e.b.spec.rare then return L["rare"], "dim" end
  if s == "off" then return L["nothing for you"], "dim" end
  return "", "dim"
end
-- the box on the card; returns its height (0 = nothing to say). page = in the big window, outside too
function RW.Condition(c, x, y, w, e, page)
  local spec, chk = e.b.spec, e.chk
  if e.state == "dead" then return 0 end
  local miss = e.state == "missing"
  local head, colr
  if miss and chk.quest and not chk.quest.who then head, colr = L["Only during a quest:"], RED
  elseif miss then head, colr = L["Comes only if somebody brings:"], RED
  elseif #chk.needs > 0 then
    local mine = true
    for _, n in ipairs(chk.needs) do if n.who ~= "you" then mine = false end end
    head, colr = mine and L["You have what is needed:"] or L["Your group has what is needed:"], GREEN
  elseif spec.call then head, colr = L["Comes when you do this:"], BLUE
  elseif spec.after then head, colr = L("Comes when %s dies", spec.after), BLUE
  else return 0 end
  local yy = y + 7
  c:Text(x + 9, yy, w - 18, head, 12, colr)
  yy = yy + 19
  local iw = w - 18
  if chk.quest and miss and not chk.quest.who then
    local id = chk.quest.id
    local info = QS:Info(id)
    c:Icon(x + 9, yy + 1, 15, QUEST)
    c:Text(x + 30, yy, iw - 40, RW.Title(id), 12, "gold")
    c:Icon(x + w - 22, yy, 13, CROSS)
    yy = yy + 16
    local g, p = nil, nil
    for _, k in ipairs(info and info.givers or {}) do g = g or k; if RG.inst and not p and RG.Spots(k)[1] then g, p = k, RG.Spots(k)[1] end end
    local t = (chk.quest.sure and L["nobody in your group has it"] or L["not in your quest log"]) .. (g and ". " .. L("You get it from %s", D:Name(g)) or "")
    local _, h = c:Text(x + 30, yy, iw - 22, t, 12, "dim", { wrap = true })
    yy = yy + h + 5
    if p and not page and RG.CanPick() then
      local spot = { stop = "accept", key = p.key, x = p.x, y = p.y, title = D:Name(g) }
      c:Button(x + 30, yy, 0, 20, RG.IsPicked(spot) and L["Stop leading me"] or L("Lead me to %s", D:Name(g)), function() RG.PickSpot(spot); RG.MapAt(spot, true); RW.Soon(0.05) end)
      yy = yy + 25
    end
  end
  for _, n in ipairs(chk.needs) do
    local r = RW.Need(n)
    c:Card(x + 6, yy - 1, w - 12, 30, { flat = true, item = n.id })
    c:Icon(x + 10, yy + 1, 26, r.icon, r.q)
    local hw = 92
    c:Text(x + 44, yy, iw - 44 - hw, r.name, 12, r.q)
    if r.from then c:Text(x + 44, yy + 15, iw - 44 - (r.ok and 20 or hw), r.from, 11, "dim") end
    c:Text(x + w - 26, yy + 1, hw, r.have, 11, r.ok and "dim" or RED, { right = true })
    c:Icon(x + w - 22, yy + 1, 13, r.ok and TICK or CROSS)
    yy = yy + 33
    if not r.ok and not page and r.src.x and RG.CanPick() then
      local b = r.src.boss and e.of and e.of[r.src.boss]
      if not (b and b.state == "dead") then
        local get = not r.src.boss and RG.State().get
        local on = RG.IsPicked(r.src.boss and { name = r.src.boss, x = r.src.x, y = r.src.y } or r.src) or get and get[n.id] ~= nil or false
        c:Button(x + 44, yy, 0, 20, on and L["Stop leading me"] or L["Lead me to it"], function() RG.Fetch(n.need); RG.MapAt(r.src, true); RW.Soon(0.05) end,
          { tip = { L["Lead me to it"], L["EverArrow leads you there and shows it on its dungeon map."] } })
        yy = yy + 25
      end
    end
  end
  if spec.call and not (miss and chk.quest and not chk.quest.who) then
    local cw = iw
    local id = "call:" .. e.b.name
    local notes = not page and RG.State() or nil
    local done = notes and notes.count and notes.count[id] or 0
    if notes and notes.ev[id] then done = spec.n or 1 end
    if spec.n and notes and not miss then
      cw = iw - 62
      c:Text(x + w - 32, yy, 60, L("%d of %d", done, spec.n), 12, "text", { right = true })
      if done < spec.n then
        c:Button(x + w - 28, yy - 3, 20, 20, "+", function() RW.Call(e.b) end, { tip = { L["One more done"] } })
      end
    end
    local _, h = c:Text(x + 9, yy, cw, L[spec.call], 12, miss and "dim" or "text", { wrap = true })
    yy = yy + max(h, spec.n and not miss and 16 or 0) + 4
  end
  c:Card(x, y, w, yy - y + 3, { under = true, fill = "bg", alpha = 0.8, line = colr })
  return yy - y + 3
end
-- one more keg broken
function RW.Call(b)
  local n, id = RG.State(), "call:" .. b.name
  for _, s in ipairs(P.steps or {}) do if s.stop and s.run and s.stop.spec and s.stop.spec.id == id then RG.Next(s); RW.Soon(0.02); return end end
  n.count = n.count or {}
  n.count[id] = min((n.count[id] or 0) + 1, b.spec.n or 1)
  if n.count[id] >= (b.spec.n or 1) then n.ev[id] = true end
  RW.Soon(0.02)
end

-- ------------------------------------------------------------------ a list of things to click (Size, Menu)
local pop
local function popup(anchor, items)
  if not pop then
    pop = CreateFrame("Frame", "QuesticusRunMenu", UIParent)
    -- (also the menu of the tucked-away guide: over that)
    pop:SetFrameStrata("FULLSCREEN_DIALOG"); pop:SetFrameLevel(120)
    pop:SetClampedToScreen(true)
    pop:EnableMouse(true)
    T.RFill(pop, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.88 }, 6)
    T.Border(pop, T.c.line, 6)
    pop.b = {}
    local away = 0
    pop:SetScript("OnUpdate", function(s, el)
      if s:IsMouseOver() or s.anchor and s.anchor:IsMouseOver() then away = 0 return end
      away = away + el
      if away > 1 then s:Hide() end
    end)
    pop:SetScript("OnShow", function() away = 0 end)
    if UISpecialFrames then table.insert(UISpecialFrames, "QuesticusRunMenu") end
    Q.T.OneMenu(_G["QuesticusRunMenu"])
    RW.pop = pop
  end
  if pop:IsShown() and pop.anchor == anchor then pop:Hide() return end
  local w, y = 90, 5
  for i, it in ipairs(items) do
    local b = pop.b[i]
    if not b then b = T.Button(pop, "", 90, 20); pop.b[i] = b end
    b:SetText(it[1]); b.tip = it[2]
    b.label:SetTextColor(unpack(it.sel and T.c.accent or T.c.gold))
    b:SetScript("OnClick", function() pop:Hide(); it[3]() end)
    local tw = b.label:GetStringWidth()
    if type(tw) == "number" and not Q.Secret(tw) then w = max(w, min(320, tw + 20)) end
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", 5, -y); b:Show()
    y = y + 22
  end
  for i = #items + 1, #pop.b do pop.b[i]:Hide() end
  for i = 1, #items do pop.b[i]:SetWidth(w) end
  pop:SetSize(w + 10, y + 3)
  pop.anchor = anchor
  pop:ClearAllPoints()
  pop:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -2)
  Q.T.Scale(pop, min(1.5, (Q.db.guide.scale or 1)))
  pop:Show()
end
RW.Popup = popup
function RW.SizeItems()
  local out = {}
  for i, s in ipairs(RW.SIZES) do out[i] = { L[s[2]], nil, function() RW.SetSize(s[1]) end, sel = RW.Size() == s[1] } end
  -- (the small one has no room for the button, and no menu)
  if RW.Size() == "small" then out[#out + 1] = { L["New run"], L["Start a new run (the current one goes into the history)"], function() RW.AskNew(RW.pop and RW.pop.anchor) end } end
  return out
end
-- everything of the run before is over: here, and on EverArrow's dungeon map
function RW.StartNew()
  local e = Q.Arrow and Q.Arrow.EverArrow and Q.Arrow.EverArrow()
  if type(e) == "table" and type(e.Dungeon) == "table" and type(e.Dungeon.ResetKills) == "function" then pcall(e.Dungeon.ResetKills) end
  Q.Runs:NewRun()
  RW.pick, RW.open, RW.from = nil, nil, nil
  RW.Soon(0.05)
end
-- (a click by mistake would wipe the run: asked once more)
function RW.AskNew(anchor)
  popup(anchor, { { L["Yes, start a new run"], L["Every boss is alive again, the clock starts at zero. The run so far goes into your history."], RW.StartNew }, { L["Cancel"], nil, function() end } })
end
function RW.MenuItems()
  local out = {}
  -- (in here the guide's own bar and menu are away: the way out of dungeon mode is here)
  if Q.Dungeons.ModeName() then out[1] = { L["Leave dungeon mode"], L["Back to your normal route"], Q.Dungeons.LeaveMode } end
  local s = P.steps and P.steps[1]
  if RG.On() and s and s.run then RG.MenuItems(s, function(a, b, f) out[#out + 1] = { a, b, f } end) end
  out[#out + 1] = { L["New run"], L["Start a new run (the current one goes into the history)"], function() RW.AskNew(RW.pop and RW.pop.anchor) end }
  out[#out + 1] = { L["Past runs"], L["Your runs: completion time, gold, XP, loot (and who got it) and the averages"], RW.Past }
  if not RG.On() then out[#out + 1] = { L["Back to my route"], nil, RG.Leave } end
  if Q.Today.CanStop() then out[#out + 1] = { L["Stop"], L["Stop what you're doing and go back to the menu: what would you like to do today?"], Q.Today.Stop } end
  out[#out + 1] = { L["Tuck away"], nil, function() Q.Tuck.Tuck() end }
  out[#out + 1] = { L["Close"], nil, function() Q:HideGuide() end }
  return out
end
function RW.Past() if Q.Hub then Q.Hub.Show("dungeons", "runs") end end

-- ------------------------------------------------------------------ painting
local W = { small = 470, normal = 330, large = 330 }
RW.W = W
local HEADS, ROWS = 7, 9
RW.top = 0
local board, host, canvas          -- (board: RG.Board() of the last paint)
local function sel()
  if not board then return nil end
  if RW.pick then for _, e in ipairs(board.list) do if e.b.name == RW.pick then return e, true end end end
  return board.next, false
end
RW.Selected = sel
-- a click on a boss: his card; on EverArrow's map too, when that's open. Again: back to the one you're on
function RW.Click(e)
  if RW.Size() == "small" then
    if RW.open == e.b.name then RW.open = nil else RW.open = e.b.name end
    RW.pick = RW.open
  else RW.pick = RW.pick ~= e.b.name and board and board.next ~= e and e.b.name or nil end
  if e.b.x then RG.MapAt({ name = e.b.name, x = e.b.x, y = e.b.y }, true) end
  RW.Draw()
end
function RW.Toggle(e)
  local entry = BT:Current()
  if not entry then return end
  BT:SetKilled(entry.area, e.b.name, e.state ~= "dead")
  if e.state ~= "dead" then RW.pick, RW.open = nil, nil end
  RW.Soon(0.05)
end
local function look(e) return { nid = e.b.nid, name = e.b.name, icon = e.icon, display = e.display } end
local function faceTip(e)
  return function()
    local t = { e.name, (stateText(e)) }
    if e.state == "dead" then
      for _, l in ipairs(Q.Runs:LootOf(e.b.name)) do t[#t + 1] = (l.link or "?") .. ((l.n or 1) > 1 and " x" .. l.n or "") .. "  " .. tostring(l.who or "?") end
    else
      for _, q in ipairs(e.b.qs) do t[#t + 1] = q.text end
    end
    t[#t + 1] = L["Click: his loot. Right-click: killed / not killed."]
    return t
  end
end
local function head(c, x, y, s, e, back)
  local mark, lock = markOf(e)
  c:Face(x, y, s, look(e), { dead = e.state == "dead", ring = ringOf(e, RW.pick == e.b.name), back = back, mark = mark, lock = lock,
    fn = function() RW.Click(e) end, right = function() RW.Toggle(e) end, tip = faceTip(e) })
end
-- a block for each boss: how far you are at a glance
local function strip(c, x, y, w, list)
  local n = #list
  if n == 0 then return end
  local gap = n > 24 and 1 or 2
  local bw = (w - gap * (n - 1)) / n
  for i, e in ipairs(list) do
    local bx = x + (i - 1) * (bw + gap)
    local s = e.state
    local k = s == "dead" and "accent" or s == "next" and "gold" or s == "missing" and RED or s == "skipped" and BLUE or "dim"
    if s == "dead" or s == "next" then c:Rect(bx, y, bw, 4, k, 1)
    else c:Rect(bx, y, bw, 4, k, s == "todo" and 0.45 or s == "off" and 0.22 or 0.6); c:Rect(bx + 1, y + 1, max(0.001, bw - 2), 2, "bg", 1) end
  end
end
local function now_()
  local r = Q.Runs and Q.Runs:Current()
  if not r then return "0:00" end
  return Q.Runs.Clock(r.done or ((r.ended or (GetServerTime or time)()) - r.start))
end
-- own: another board than the window's, which moves its time itself (the quick look of the tucked window); returns the time's text
-- (most: the words may go that far)
local function clock(c, x, y, tight, own, most)
  local run = Q.Runs and Q.Runs:Current()
  c:Icon(x, y, 13, Q.MEDIA .. "clock", nil, { color = "accent" })
  local fs = c:Text(x + 18, y, 52, now_(), 12, "text")
  if not own then RW.tick = function() fs:SetText(now_()) end end
  -- (the mouse over the amount: where it comes from)
  local mx, mw = x + (tight and 60 or 70), tight and 60 or 74
  c:Card(mx, y - 3, mw, 19, { flat = true, tip = function() return Q.Runs.IncomeTip(run) end })
  c:Text(mx + 2, y, mw - 2, Q.Runs.Money(Q.Runs.Earned(run)), 12, "gold")
  local xp = run and run.xp or 0
  local xs = c:Text(x + (tight and 122 or 146), y, 80, (BreakUpLargeNumbers and BreakUpLargeNumbers(xp) or tostring(xp)) .. " " .. L["XP"], 12, XP)
  local xw = most and xs:GetStringWidth()
  if type(xw) == "number" and not Q.Secret(xw) and x + 146 + xw > most then xs:SetText("") end
  return fs
end
RW.ClockLine = clock
local function countText() return board.ask and "" or L("%d of %d", board.dead, board.all) end
local function sizeButton(c, x, y)
  local _, b = c:Button(x, y, 0, 19, L["Size"] .. DOWN, function(s) popup(s, RW.SizeItems()) end, { right = true, tip = { L["Size"], L["Small: one line. Normal: the boss you're on. Large: every boss."] } })
  return b:GetWidth() or 60
end
-- the first head shown: around the boss you're on, or where you turned the row
local function firstHead(n, shown)
  local at = 1
  for i, e in ipairs(board.list) do if e.state == "next" then at = i; break end end
  if not board.next then at = n end
  local f = RW.from or at - 2
  return max(1, min(n - shown + 1, f))
end
function RW.Turn(d)
  local n = #(board and board.list or {})
  RW.from = max(1, min(n - HEADS + 1, firstHead(n, HEADS) + d))
  RW.Draw()
end
local function headRow(c, y, w)
  local list, s = board.list, 34
  local n = #list
  if n <= HEADS then
    local step = n > 1 and min(84, (w - 24 - s) / (n - 1)) or 0
    local x = n > 1 and (w - step * (n - 1) - s) / 2 or (w - s) / 2
    for i, e in ipairs(list) do
      if i < n then c:Rect(x + (i - 1) * step + s, y + s / 2 - 1, max(0.001, step - s), 2, e.state == "dead" and "accent" or "line", 1) end
      head(c, x + (i - 1) * step, y, s, e)
    end
    return
  end
  local f = firstHead(n, HEADS)
  local x0, step = 28, (w - 56 - s) / (HEADS - 1)
  for k = 0, HEADS - 1 do if list[f + k] then head(c, x0 + k * step, y, s, list[f + k]) end end
  c:Button(5, y + 7, 18, 20, "<", function() RW.Turn(-HEADS + 1) end, { dim = f <= 1 })
  c:Button(w - 5, y + 7, 18, 20, ">", function() RW.Turn(HEADS - 1) end, { right = true, dim = f > n - HEADS })
end
-- the boss: picture, name, quest, what makes him come, loot, the arrow and the map
local function card(c, y, w, e)
  local y0 = y
  local k = T.c.bg2
  local back = { min(1, k[1] + T.c.accent[1] * 0.08), min(1, k[2] + T.c.accent[2] * 0.06), min(1, k[3] + T.c.accent[3] * 0.05) }
  c:Rect(0, y, w, 1, "accent", 0.9)
  y = y + 10
  local mark, lock = markOf(e)
  c:Face(11, y, 48, look(e), { dead = e.state == "dead", ring = e.state == "next" and "gold" or "accent", back = back, mark = mark, lock = lock,
    right = function() RW.Toggle(e) end, tip = faceTip(e) })
  local st, sc = stateText(e)
  local far = e.state == "next" and P.steps and P.steps[1] and P.steps[1].stop and P.steps[1].stop.x and RG.Yards(P.steps[1])
  far = far and far > 0 and L("about %d yd", far) or nil
  if far then c:Text(w - 11, y + 26, 90, far, 12, "dim", { right = true }) end
  c:Text(w - 11, y + 7, 128, st, 12, sc, { right = true })
  c:Text(70, y + 5, w - 70 - (#st > 14 and 142 or #st > 6 and 96 or 60), e.name, 14, "gold")
  local q = e.b.qs[1]
  if q then
    c:Icon(70, y + 26, 13, QUEST)
    c:Text(87, y + 26, w - 98 - (far and 94 or 0), RW.Title(q.id) .. (#e.b.qs > 1 and " " .. L("and %d more", #e.b.qs - 1) or ""), 12, "dim")
  else
    local room = RG.Room(e.b.x, e.b.y)
    c:Text(70, y + 26, w - 81 - (far and 94 or 0), room and L("Where: %s", room) or L["no quest for you"], 12, "dim")
  end
  y = y + 58
  local h = RW.Condition(c, 11, y, w - 22, e)
  if h > 0 then y = y + h + 9 end
  if e.b.spec.tip and e.state ~= "dead" then
    local _, th = c:Text(11, y, w - 22, L[e.b.spec.tip], 12, "dim", { wrap = true })
    y = y + th + 8
  end
  local n = floor((w - 22) / 50)
  local loot = RW.Loot(e, n)
  if e.state == "dead" then
    -- (what he left, and who got it)
    local got = Q.Runs:LootOf(e.b.name)
    loot = {}
    for i, l in ipairs(got) do if i <= n and l.id then loot[#loot + 1] = { id = l.id, up = l.up } end end
  end
  if #loot > 0 then
    lootIcons(c, 13, y, 36, loot, { gap = 14, pct = e.state ~= "dead" })
    y = y + 36 + (e.state ~= "dead" and 22 or 8)
  elseif e.state ~= "dead" then
    c:Text(11, y, w - 22, L["No loot known yet."], 12, "dim"); y = y + 20
  end
  -- EverArrow: the map with him on it, the arrow to him
  local x = 11
  if RG.CanPick() then
    local spot = { name = e.b.name, x = e.b.x, y = e.b.y }
    x = x + c:Button(x, y, 0, 20, L["Map"], function() if e.b.x then RG.MapAt(spot) else RG.Map() end end, { tip = { L["Dungeon map"], L["EverArrow's map of this dungeon, with this boss in the middle."] } }) + 5
    if e.b.x and e.state ~= "dead" and e.state ~= "missing" then
      local on = RG.IsPicked(spot)
      if on or e.state ~= "next" then
        x = x + c:Button(x, y, 0, 20, on and L["Stop leading me"] or L["Lead me here"], function() RG.PickSpot(spot); RW.Soon(0.05) end,
          { sel = on, tip = { L["Lead me here"], L["EverArrow leads you to this boss first. Click again to go back to the run's order."] } }) + 5
      end
    end
  end
  c:Button(w - 11, y, 0, 20, L["More"], function() local en = BT:Current(); if en then BT:ShowBoss(en, e.b) end end, { right = true, tip = { L["All his loot, recipes, the fight and your runs"] } })
  y = y + 28
  c:Rect(0, y, w, 1, "accent", 0.9)
  c:Rect(0, y0, w, y - y0, back, RW.Alpha() * 0.85, true)
  return y + 1
end
-- a stop with a guide (the library skip): its steps, a number each, under its line. Click = ticked, the next one lights up; returns where they end
-- how high the window may get on this screen
local function screenRoom()
  local f, high = Q.Guide.Frame(), UIParent:GetHeight()
  return type(high) == "number" and high > 0 and high * 0.92 / (f and f:GetScale() or 1) or 900
end
-- about how wide a text is at size 13 (Chinese and Korean signs are twice as wide)
local function letters(t)
  local n = strlenutf8 and strlenutf8(t) or #t
  return n * (#t > n * 2.3 and 13.5 or 6.6)
end
-- how high all of a guide's steps are, about
local function guideNeed(stop, w)
  local h = stop.last and ceil(letters(stop.last) / (w - 60)) * 16 + 15 or 0
  for _, t in ipairs(stop.guide) do h = h + ceil(letters(t) / (w - 60)) * 16 + 15 end
  return h + (stop.note and ceil(letters(stop.note) / (w - 32)) * 15 + 9 or 0)
end
local function guideRows(c, y, w, s)
  local stop = s.stop
  local at = RG.GuideAt(stop)
  local function row(i, text, last)
    local done, now = i <= at, i == at + 1
    local _, h = c:Text(44, y + 6, w - 60, text, 13, done and "dim" or now and "gold" or "text", { wrap = true })
    h = max(28, (h or 14) + 12)
    c:Card(10, y, w - 20, h, { flat = not now, sel = now, under = true, fn = not last and function() RG.GuideTick(s, i); RW.Soon(0.05) end or nil,
      tip = not last and { done and L["Click: not done yet, back to this step"] or L["Click when you've done this step"] } or nil })
    c:Round(16, y + 4, 20, 20, done and "bg2" or now and "accent" or "bg2", 1, not now and "line" or nil)
    if done then c:Icon(20, y + 8, 12, TICK) else c:Text(16, y + 8, 20, tostring(i), 12, now and "bg" or "text", { center = true }) end
    y = y + h + 3
  end
  y = y + 2
  -- (higher than the screen has room for: the last one you ticked, the one you're on and the next)
  local all = {}
  for i, t in ipairs(stop.guide) do all[i] = t end
  if stop.last then all[#all + 1] = stop.last end
  local from, to = 1, #all
  if y + guideNeed(stop, w) + 50 > screenRoom() then from = max(1, min(at, #all - 2)); to = min(#all, from + 2) end
  for i = from, to do row(i, all[i], i > #stop.guide) end
  if stop.note then local _, h = c:Text(16, y + 3, w - 32, stop.note, 12, "dim", { wrap = true }); y = y + (h or 14) + 9 end
  return y
end
-- (open: RW.guides[stop.id])
RW.guides = {}
function RW.FlipGuide(s) RW.guides[s.stop.id] = not RW.guides[s.stop.id] or nil; RW.Draw() end
local function guideOpen(s) return s.stop.guide ~= nil and RW.guides[s.stop.id] == true end
-- the next steps: click = the arrow goes there first
local function stepRows(c, y, w, steps, most)
  local n, bosses = 0, 0
  for _, r in ipairs(steps) do
    local s = r.s
    if n < most then
      n = n + 1
      local spot = RG.PickOfStep(s)
      local on = spot and RG.CanPick() and RG.IsPicked(spot)
      local first = r.i == 1 and not (RG.CanPick() and RG.Picked())
      local guide, open = s.stop.guide, guideOpen(s)
      local t = { s.task.short or "?" }
      -- (a guide's steps are a click away, not in the tooltip)
      if guide then t[2] = L["Press Done when it's done."]; t[3] = open and L["Click: hide the steps"] or L["Click: show all the steps"]
      else for _, l in ipairs(s.task.lines) do t[#t + 1] = (l:gsub("^%s+", "")) end end
      if guide then -- nothing
      elseif spot and spot.x and RG.CanPick() then t[#t + 1] = on and L["Click: back to the run's order"] or L["Click: EverArrow leads you here first"] end
      t[#t + 1] = L["Right-click: more (skip, other parts ...)"]
      c:Card(5, y, w - 10, 22, { flat = not (on or open), sel = on or open, tip = t, right = function(f) Q.Guide:Menu(r.i, f) end,
        fn = guide and function() RW.FlipGuide(s) end or function() if spot and spot.x and RG.PickSpot(spot) then RG.MapAt(spot, true) end; RW.Soon(0.05) end })
      c:Icon(12, y + 3, 15, s.task.tex)
      local ev = s.stop.kind == "event"
      local rw = ev and 60 or (on or first) and 20 or 0
      if guide then c:Text(34, y + 4, 10, open and "-" or "+", 13, "accent"); c:Text(46, y + 4, w - 58 - rw, s.task.text .. Q.Color(T.HEX.dim, "  " .. L("%d steps", #guide + (s.stop.last and 1 or 0))), 12, "text")
      else c:Text(34, y + 4, w - 46 - rw, s.task.text, 12, "text") end
      if ev then c:Button(w - 10, y + 2, 0, 18, L["Done"], function() RG.Next(s); RW.Soon(0.05) end, { right = true })
      elseif on or first then c:Icon(w - 26, y + 4, 13, Q.MEDIA .. "arrow", nil, { color = GREEN }) end
      y = y + 23
      if open then y = guideRows(c, y, w, s) end
    elseif s.stop.kind == "boss" then bosses = bosses + 1 end
  end
  if bosses > 0 then c:Text(12, y + 3, w - 24, bosses == 1 and L["and 1 more boss"] or L("and %d more bosses", bosses), 12, "dim"); y = y + 22 end
  return y
end
-- your quests that are nobody's in particular: done on the way, wherever you come across them
local WAYS = 4
local function wayRows(c, y, w)
  local l = not board.ask and board.way or {}
  for i = 1, min(#l > WAYS and WAYS - 1 or WAYS, #l) do
    local q = l[i]
    c:Card(5, y, w - 10, 22, { flat = true, tip = { RW.Title(q.qid), q.text, #q.list == 0 and L["No spot known in here yet: you'll come across this one on the way."] or nil } })
    c:Icon(12, y + 4, 14, QUEST)
    c:Text(34, y + 4, w - 46, Q.Color(T.HEX.gold, RW.Title(q.qid)) .. "  " .. q.text, 12, "text")
    y = y + 23
  end
  if #l > WAYS then c:Text(34, y + 3, w - 46, L("and %d more", #l - WAYS + 1), 12, "dim"); y = y + 20 end
  return y
end
-- a boss as a line of the large window
local function bossRow(c, y, w, e)
  local s = 26
  local on = RW.pick == e.b.name
  c:Card(5, y, w - 10, 31, { flat = not on, sel = on, fn = function() RW.Click(e) end, right = function() RW.Toggle(e) end, tip = faceTip(e) })
  head(c, 11, y + 2, s, e)
  local x = w - 12
  if e.state == "dead" then
    c:Text(x, y + 9, 60, e.t and Q.Runs.Clock(e.t) or "", 12, "dim", { right = true }); x = x - 60
  elseif e.state == "missing" and #e.chk.needs > 0 then
    for i = #e.chk.needs, 1, -1 do
      local n = e.chk.needs[i]
      local _, icon, q = T.Kit.ItemLook(n.id)
      c:Card(x - 20, y + 5, 20, 20, { flat = true, item = n.id })
      c:Icon(x - 19, y + 6, 18, icon, q, { grey = not n.ok, alpha = n.ok and 1 or 0.6 }); x = x - 24
    end
  else
    local loot = RW.Loot(e, 4)
    x = x - #loot * 24
    lootIcons(c, x + 3, y + 5, 21, loot, { gap = 3 })
    if e.b.qs[1] then c:Icon(x - 14, y + 9, 13, QUEST); x = x - 18 end
  end
  local note = e.state == "skipped" and L["skipped"] or e.state == "todo" and e.b.spec.after and L("after %s", e.b.spec.after) or e.b.spec.rare and e.state ~= "dead" and L["rare"] or nil
  c:Text(45, y + (note and 2 or 9), x - 50, e.name, 12, e.state == "dead" and "dim" or e.state == "off" and "text" or "gold")
  if note then c:Text(45, y + 16, x - 50, note, 11, "dim") end
  c:Rect(11, y + 31, w - 22, 1, "line", 0.5)
  return y + 32
end
-- the run is over
local function over(c, y, w)
  local run = Q.Runs:Current()
  local last = 0
  for _, k in pairs(run and run.kills or {}) do last = max(last, k.t or 0) end
  local t = run and (run.done or last > 0 and last) or nil
  c:Rect(0, y, w, 1, "accent", 0.9)
  y = y + 11
  c:Text(12, y, w - 160, L["Run done"], 15, "accent")
  c:Button(w - 10, y - 2, 0, 20, L["Past runs"], RW.Past, { right = true })
  y = y + 26
  if run then
    local av = Q.Runs:Averages(run.area, run.wing)
    local rows = { { L["Time"], t and Q.Runs.Clock(t) or "-", av and av.time and L("usually %s", Q.Runs.Clock(av.time)) }, { L["Gold"], Q.Runs.Money(Q.Runs.Earned(run)), av and L("usually %s", Q.Runs.Money(av.gold)) },
      { L["XP"], BreakUpLargeNumbers and BreakUpLargeNumbers(run.xp or 0) or tostring(run.xp or 0), av and L("usually %s", BreakUpLargeNumbers and BreakUpLargeNumbers(floor(av.xp)) or tostring(floor(av.xp))) } }
    for i, r in ipairs(rows) do
      if i == 2 then c:Card(8, y - 2, w - 16, 18, { flat = true, tip = function() return Q.Runs.IncomeTip(run) end }) end
      c:Text(12, y, 80, r[1], 12, "dim"); c:Text(96, y, 90, r[2], 12, "text")
      if r[3] then c:Text(w - 12, y, 130, r[3], 12, "dim", { right = true }) end
      y = y + 19
    end
    local got = {}
    for _, l in ipairs(run.loot or {}) do if l.up and l.id and #got < 7 then got[#got + 1] = { id = l.id, up = true } end end
    if #got > 0 then
      y = y + 4
      c:Text(12, y, w - 24, L["Better gear you got"], 12, "gold"); y = y + 20
      lootIcons(c, 13, y, 32, got, { gap = 8 }); y = y + 42
    end
  end
  return y + 4
end

-- ------------------------------------------------------------------ which half? (Blackrock Spire: one way in, nothing tells - user 2026-12-24)
-- a card for each half; returns where they end
function RW.AskPanel(c, y, w)
  c:Text(12, y, w - 24, L["Which half are you doing?"], 14, "gold")
  y = y + 24
  for _, o in ipairs(RG.Choices()) do
    local mine = o.quests > 0 and (o.quests == 1 and L["1 of your quests"] or L("%d of your quests", o.quests)) or nil
    c:Card(11, y, w - 22, 44, { line = "accent", fn = function() RG.SetPart(o.n) end, tip = { o.title, L["Questicus and EverArrow lead you through this half."] } })
    c:Text(22, y + 6, w - 44 - (mine and 122 or 0), o.title, 14, "text")
    if mine then c:Text(w - 22, y + 7, 118, mine, 12, "good", { right = true }) end
    c:Text(22, y + 25, w - 44, L("%d bosses, first %s", o.bosses, o.first or "?"), 12, "dim")
    y = y + 49
  end
  return y + 3
end
-- the prompt: a window of its own in the middle of the screen, until you answer, a boss gives it away or you close it
local ask, shut, mine
local ASKW = 340
function RW.Ask(force)
  if force then shut = nil end
  if not (RG.Asking() and (RG.On() or RW.On())) or shut then
    if ask and ask:IsShown() then mine = true; ask:Hide(); mine = nil end
    return
  end
  if not ask then
    ask = T.Window("QuesticusAskPart", ASKW, 170, "", nil)
    RW.ask = ask
    ask:SetFrameStrata("DIALOG")
    ask:ClearAllPoints(); ask:SetPoint("CENTER", 0, 140)
    -- (put away by you, not by the game hiding everything: it doesn't come back by itself)
    ask:HookScript("OnHide", function() if not mine and UIParent:IsShown() then shut = true end end)
    if UISpecialFrames then table.insert(UISpecialFrames, "QuesticusAskPart") end
    ask.c = T.Kit.New(ask, ASKW); ask.c.nobar = true
    ask.c.scroll:SetPoint("TOPLEFT", 0, -26); ask.c.scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    ask.c.scroll:EnableMouseWheel(false)
  end
  ask.title:SetText((RG.DungeonName()))
  local c = ask.c
  c.w = ASKW
  c.body:SetWidth(ASKW)
  c:Begin()
  local y = RW.AskPanel(c, 10, ASKW)
  local _, h = c:Text(12, y, ASKW - 24, L["The dungeon doesn't say which one. You can change it later in the dungeon window's Menu."], 11, "dim", { wrap = true })
  y = y + (h or 26) + 10
  c:Finish(y)
  ask:SetHeight(y + 26)
  T.Scale(ask, min(1.5, Q.db.guide.scale or 1))
  ask:Show()
end
-- a new run, or just come in: asked again
function RW.AskAgain() shut = nil; Q.After(0.3, function() RW.Ask() end) end
for _, e in ipairs({ "QC_QUESTS_CHANGED", "QC_RUN_CHANGED", "QC_PREFS_CHANGED", "QC_PLAN_UPDATED", "QC_LOOK" }) do
  -- (up: as it is now; not up: paused, left or switched off when it was asked, and on again now)
  Q:On(e, function() if ask and ask:IsShown() or RG.inst and not shut and RG.Asking() then Q.Throttle("runask", 0.2, function() RW.Ask() end) end end)
end

-- the window's frame over the guide's
local PARTS = { "bar", "foot", "opt", "xp" }
local REST = { "scroll", "prev", "strip", "list", "pause", "stop", "mylog", "more", "gather" }
local function make(frame)
  host = CreateFrame("Frame", "QuesticusRunWindow", frame)
  host:SetAllPoints()
  host:EnableMouse(true)
  host:RegisterForDrag("LeftButton")
  local g = Q.db.guide
  local function start() if not Q.db.guide.locked then frame:StartMoving() end end
  local function stop()
    frame:StopMovingOrSizing()
    g = Q.db.guide
    local at = Q.T.PlaceOf(frame)
    if at then g.at = at else Q.T.PlaceAt(frame, g.at) end
    frame.ccOwnSpot, frame.__fromDock = true, nil
    if Q.Hub then Q.Hub.Rail() end
    Q.Slide.Follow(true)
  end
  host:SetScript("OnDragStart", start)
  host:SetScript("OnDragStop", stop)
  host:SetScript("OnMouseUp", function(s, btn) if btn == "RightButton" then popup(s, RW.MenuItems()) end end)
  -- (closed by you: it isn't only there for the run any more)
  host:SetScript("OnHide", function() if not Q.Guide.tucking and not Q.Tuck.On() and not Q.loggingOut and UIParent:IsShown() and not frame:IsShown() and Q.char then Q.char.runLent = nil end end)
  canvas = T.Kit.New(host, 330)
  canvas.scroll:SetAllPoints(host); canvas.nobar = true
  -- (a drag that starts on the board moves the window too)
  canvas.scroll:SetScript("OnMouseWheel", function(_, d) RW.Wheel(d) end)
  RW.host, RW.canvas = host, canvas
  local acc = 0
  host:SetScript("OnUpdate", function(_, el)
    acc = acc + el
    if acc < 1 then return end
    acc = 0
    if RW.tick then RW.tick() end
    if RW.shown then Q.RunOut.Check(RW.Soon) end
    RW.PickCheck()
  end)
end
-- the wheel: over the lines of the large window the lines, else the heads
function RW.Wheel(d)
  if board and board.ask then return end
  if RW.Size() == "large" and (RW.rows or 0) > (RW.fit or ROWS) then RW.top = max(0, min(RW.rows - (RW.fit or ROWS), (RW.top or 0) - d * 2)); RW.Draw()
  elseif board and not board.ask and #board.list > HEADS and RW.Size() ~= "small" then RW.Turn(-d) end
end

-- the next heads (few bosses: all of them; alive: only those who live), how many more there are
function RW.Heads(board, alive)
  local list, more = {}, 0
  if #board.list <= 4 and not alive then return board.list, 0 end
  for _, e in ipairs(board.list) do
    if e.state == "next" or e.state == "todo" or e.state == "skipped" and #list > 0 then if #list < 3 then list[#list + 1] = e else more = more + 1 end end
  end
  -- (nothing in here is for you: the first that still live)
  if #list == 0 then for _, e in ipairs(board.list) do if e.state ~= "dead" then if #list < 3 then list[#list + 1] = e else more = more + 1 end end end end
  if #list == 0 and not alive then for i = max(1, #board.list - 2), #board.list do list[#list + 1] = board.list[i] end end
  return list, more
end
-- for the run tucked away (TuckRun.lua): the time, a head without a click, the blocks, a boss's word
RW.Time, RW.Strip, RW.StateText = now_, strip, stateText
function RW.Head(c, x, y, s, e)
  local mark, lock = markOf(e)
  return c:Face(x, y, s, look(e), { dead = e.state == "dead", ring = ringOf(e), mark = mark, lock = lock })
end
local function paintSmall(c, w)
  clock(c, 11, 13, true)
  c:Card(w - 27, 10, 18, 18, { flat = true, fn = Q.Guide.Close, tip = { L["Tuck away"] } })
  c:Icon(w - 23, 14, 10, Q.MEDIA .. "i_close", nil, { color = "dim" })
  local bx = w - 32 - sizeButton(c, w - 32, 9) - 8
  if board.ask then c:Rect(0, 38, w, 1, "line", 1); return RW.AskPanel(c, 48, w) end
  local list, more = RW.Heads(board)
  if more > 0 then c:Text(bx, 13, 26, "+" .. more, 12, "dim", { right = true }); bx = bx - 28 end
  for i = #list, 1, -1 do head(c, bx - 28, 5, 27, list[i]); bx = bx - 32 end
  c:Text(bx - 4, 13, max(20, bx - 206), countText(), 12, "dim", { right = true })
  strip(c, 11, 40, w - 34, board.list)
  local y = 52
  local e
  for _, x in ipairs(board.list) do if x.b.name == RW.open then e = x end end
  if e then
    c:Rect(0, y, w, 1, "line", 1)
    local loot, all = RW.Loot(e, 6)
    local x = w - 13 - #loot * 46 + 10
    c:Text(12, y + 10, max(60, x - 24), e.name, 13, "gold")
    local st, sc = stateText(e)
    c:Text(12, y + 29, max(60, x - 24), st ~= "" and st or #all.ups > 0 and L("%d upgrades", #all.ups) or "", 12, sc)
    if #loot > 0 then lootIcons(c, x, y + 9, 36, loot, { gap = 10, pct = true }) else c:Text(w - 12, y + 19, 200, L["No loot known yet."], 12, "dim", { right = true }) end
    y = y + 70
    local h = RW.Condition(c, 11, y, w - 22, e)
    if h > 0 then y = y + h + 8 end
  end
  -- (a guide you're on: its line here too, it's the way itself)
  for i, s in ipairs(P.steps or {}) do
    if s.run and s.stop and s.stop.guide then
      c:Rect(0, y, w, 1, "line", 1)
      y = stepRows(c, y + 4, w, { { s = s, i = i } }, 1) + 3
      break
    end
  end
  -- (it's over: what to do before you leave)
  if Q.RunOut.Over(board) and Q.RunOut.Height() > 0 then
    c:Rect(0, y, w, 1, "line", 1)
    y = Q.RunOut.Draw(c, y, w) + 3
  end
  return y
end
-- Stop: the run guide and everything else off, the menu in its place (Today.lua)
local function stopButton(c, x, y)
  if not Q.Today.CanStop() then return end
  return c:Button(x, y, 0, 21, L["Stop"], function() Q.Today.Stop() end, { tip = { L["Stop"], L["Stop what you're doing and go back to the menu: what would you like to do today?"] } })
end
local function paint(c, w)
  local size = RW.Size()
  if size == "small" then return paintSmall(c, w) end
  -- the title line
  c:Rect(2, 2, w - 4, 24, "head1", RW.Alpha() * 0.9, true)
  c:Rect(2, 26, w - 4, 1, "line", 1)
  c:Card(w - 24, 5, 18, 18, { flat = true, fn = Q.Guide.Close, tip = { L["Tuck away"] } })
  c:Icon(w - 20, 9, 10, Q.MEDIA .. "i_close", nil, { color = "dim" })
  local x = w - 30 - sizeButton(c, w - 30, 4) - 8
  c:Text(x, 8, 60, countText(), 12, "dim", { right = true })
  c:Text(11, 7, x - 74, RW.name or "", 13, "accent")
  local y = 27 + (Q.Hub and Q.Hub.BarH() or 0)
  local clockY = y + 8
  if board.ask then clock(c, 11, clockY) end
  RW.over = nil
  if board.ask then
    y = RW.AskPanel(c, y + 34, w) + 4
    c:Rect(11, y, w - 22, 1, "line", 0.8)
    local mw = c:Button(10, y + 7, 0, 21, L["Menu"], function(s) popup(s, RW.MenuItems()) end, { tip = { L["Menu"], L["The map, other parts of the dungeon, only the bosses you need, new run, past runs"] } })
    stopButton(c, 14 + mw, y + 7)
    return y + 36
  end
  -- (the game doesn't always tell that it's a new one - user 2026-12-28: "Need a way to manually reset runs for when it doesn't detect a new run
  -- properly")
  local nw = 0
  if not RW.over then
    nw = c:Button(w - 10, y + 5, 0, 19, L["New run"], RW.AskNew, { right = true, tip = { L["New run"], L["Questicus didn't notice that this is a new run? This sets every boss back to alive and the clock to zero. The run so far goes into your history."] } })
  end
  clock(c, 11, clockY, nil, nil, w - 10 - nw - 6)
  headRow(c, y + 28, w)
  strip(c, 11, y + 71, w - 22, board.list)
  y = y + 84
  -- (the height you gave it by its corner: more or fewer lines, and the buttons stay at the bottom)
  local own = RW.Cfg()[size .. "H"]
  local fr = Q.Guide.Frame()
  if fr and fr.sizing == true then own = fr:GetHeight() end
  if type(own) ~= "number" or Q.Secret(own) then own = nil end
  local steps, me = {}, sel()
  local leave
  for i, s in ipairs(P.steps or {}) do
    if s.run and s.stop then
      if s.stop.kind == "leave" then leave = s; steps[#steps + 1] = { s = s, i = i }
      -- (the boss on the card isn't a line under it as well)
      elseif not (board.next and s.stop.kind == "boss" and s.stop.name == board.next.b.name and me == board.next) then steps[#steps + 1] = { s = s, i = i } end
    end
  end
  -- (only here for the library: no boss is next, but nothing is over either)
  local errand = not leave and #steps > 0 and Q.Library.Choice() == "lib"
  if me and (not leave or RW.pick) then y = card(c, y, w, me)
  elseif (leave or not board.next) and not errand then y = over(c, y, w) end
  RW.over = leave ~= nil
  if #(board.way or {}) > 0 then y = wayRows(c, y + 5, w) end
  -- (it's over: the lockbox, thanks, the way home - RunOut.lua)
  local out = Q.RunOut.Over(board)
  local outH = out and Q.RunOut.Height() or 0
  if size == "large" then
    local killed, rest, miss = {}, {}, {}
    for _, e in ipairs(board.list) do
      if e.state == "dead" then killed[#killed + 1] = e elseif e.state == "missing" then miss[#miss + 1] = e elseif e ~= me then rest[#rest + 1] = e end
    end
    local rows = {}
    if #killed > 0 then
      c:Card(5, y + 1, w - 10, 22, { flat = true, fn = function() RW.killed = not RW.killed; RW.Draw() end })
      c:Icon(12, y + 5, 14, TICK)
      c:Text(32, y + 5, 160, L("%d killed", #killed), 12, "dim")
      c:Text(w - 14, y + 5, 80, RW.killed and L["Hide"] or L["Show"], 12, "accent", { right = true })
      y = y + 25
      if RW.killed then for _, e in ipairs(killed) do rows[#rows + 1] = e end end
    end
    for _, e in ipairs(rest) do rows[#rows + 1] = e end
    if #miss > 0 then rows[#rows + 1] = false; for _, e in ipairs(miss) do rows[#rows + 1] = e end end
    RW.rows = #rows
    -- (quests and doors: the lines the bosses aren't)
    local other = {}
    for _, r in ipairs(steps) do if r.s.stop.kind ~= "boss" then other[#other + 1] = r end end
    -- (as many lines as the screen has room for: the wheel shows the rest)
    local room = screenRoom()
    -- (you made it lower by its corner: fewer lines, the wheel shows the rest)
    local mine = own
    if mine then room = min(room, max(200, mine)) end
    -- (a guide folded open under its line needs its room)
    local opened, extra = nil, 0
    for _, r in ipairs(other) do if guideOpen(r.s) then opened = true; extra = extra + guideNeed(r.s.stop, w) end end
    local function lines(more) return floor((room - y - 41 - 20 - outH - extra - more) / 32) end
    local fit = lines(#other > 0 and min(3, #other) * 23 + 4 or 0)
    -- (hardly any: the bosses first, the other steps are in the normal size)
    if fit < 3 and #other > 0 and not opened then other = {}; fit = lines(0) end
    fit = max(1, min(type(mine) == "number" and 30 or ROWS, fit))
    RW.fit = fit
    RW.top = max(0, min(max(0, #rows - fit), RW.top or 0))
    local y0 = y
    for i = RW.top + 1, min(#rows, RW.top + fit) do
      if rows[i] then y = bossRow(c, y, w, rows[i])
      else c:Text(12, y + 11, w - 24, L["Not this run, unless somebody brings:"], 12, RED); y = y + 32 end
    end
    if #rows > fit then
      c:Slide(w - 4, y0, y - y0 - 1, #rows, fit, RW.top, function(v) if v ~= RW.top then RW.top = v; RW.Draw() end end)
      c:Text(12, y + 4, w - 24, L("%d-%d of %d, mouse wheel for more", RW.top + 1, min(#rows, RW.top + fit), #rows), 11, "dim"); y = y + 20
    end
    if #other > 0 then y = stepRows(c, y + 4, w, other, 3) end
  elseif #steps > 0 then
    -- (your own height: as many lines as it holds, with room for "and 3 more bosses" when they don't all fit)
    local most = leave and 1 or 4
    if own and not leave then
      local room = own - y - 46
      most = #steps * 23 <= room and #steps or max(1, floor((room - 22) / 23))
    end
    y = stepRows(c, y + 5, w, steps, most)
  end
  if out then y = Q.RunOut.Draw(c, y, w) end
  -- under it all
  if own then y = max(y, own - 41) end
  y = y + 6
  c:Rect(11, y, w - 22, 1, "line", 0.8)
  y = y + 6
  if RW.over or not board.next and not errand then
    local bx = w - 10
    bx = bx - c:Button(bx, y, 0, 21, L["Run again"], RW.StartNew, { right = true, tip = { L["Run again"], L["Start a new run (the current one goes into the history)"] } }) - 5
    bx = bx - c:Button(bx, y, 0, 21, L["Back to my route"], RG.Leave, { right = true })
    -- (long words: a line of its own under them)
    local sw, sb = stopButton(c, 10, y)
    if sw and 10 + sw + 8 > bx then
      y = y + 25
      sb:ClearAllPoints(); sb:SetPoint("TOPLEFT", c.body, "TOPLEFT", 10, -y)
    end
  else
    local mw = c:Button(10, y, 0, 21, L["Menu"], function(s) popup(s, RW.MenuItems()) end, { tip = { L["Menu"], L["The map, other parts of the dungeon, only the bosses you need, new run, past runs"] } })
    stopButton(c, 14 + mw, y)
    if me then
      local bx = w - 10
      if me.state ~= "missing" then
        bx = bx - c:Button(bx, y, 0, 21, me.state == "dead" and L["Not killed"] or L["Killed"], function() RW.Toggle(me) end, { right = true, tip = { L["Ticks him off by hand. Questicus does it by itself when he dies."] } }) - 5
      end
      if me.state == "next" and P.steps and P.steps[1] and P.steps[1].run and P.steps[1].stop.name == me.b.name then
        c:Button(bx, y, 0, 21, L["Skip"], function() RG.Next(P.steps[1]); RW.Soon(0.05) end, { right = true, tip = { L["Leave it out of this run"] } })
      end
    end
  end
  return y + 29
end

-- the run's name, and to each boss of the board the others by name (his card's helpers) and the guide book's picture of him
local function dress(board)
  RW.name = (RG.DungeonName())
  if board.part.title and not board.ask then RW.name = RW.name .. " - " .. L[board.part.title] end
  local of = {}
  for _, e in ipairs(board.list) do of[e.b.name] = e; e.of = of end
  if not RW.pics or RW.pics.inst ~= RG.inst then
    RW.pics = { inst = RG.inst }
    local en = BT:Current()
    for _, b in ipairs(en and BT:List(en) or {}) do RW.pics[b.name] = b end
  end
  for _, e in ipairs(board.list) do
    local b = RW.pics[e.b.name]
    e.nid, e.loot = e.b.nid, b and b.loot
    if b then e.icon, e.display = b.icon, b.display end
  end
  return board
end
-- the board as it is now, without the window (nil: not in a dungeon run)
function RW.Board()
  if not RW.On() then return nil end
  local b = RG.Board()
  return b and #b.list > 0 and dress(b) or nil
end
-- the window with this boss picked
function RW.Pick(name)
  Q:ShowGuide()
  if not RW.shown then return end
  RW.pick = name
  if RW.Size() == "small" then RW.open = name end
  RW.Draw()
end

local lastNext
-- draws it over the guide's window: true = the guide has nothing to draw
function RW.Draw()
  local frame = Q.Guide.Frame and Q.Guide.Frame()
  if not frame then return false end
  local on = RW.On()
  if on then board = RG.Board(); on = board ~= nil and #board.list > 0 end
  if not on then
    if RW.shown then
      RW.shown, RW.tick, board = false, nil, nil
      host:Hide()
      if pop then pop:Hide() end
      for _, k in ipairs(PARTS) do if frame[k] then frame[k]:Show() end end
      glass(frame, false)
      if frame.grip then frame.grip:SetFrameLevel((frame:GetFrameLevel() or 1) + 10) end
      Q.Guide.Bounds()
      if Q.Hub then Q.Hub.Rail() end
    end
    return false
  end
  if not host then make(frame) end
  if not RW.shown then
    RW.shown = true
    RW.pick, RW.open, RW.from, RW.top = nil, nil, nil, 0
  end
  for _, l in ipairs({ PARTS, REST }) do for _, k in ipairs(l) do if frame[k] then frame[k]:Hide() end end end
  local cur = Q.Guide.Card()
  if cur then cur:Hide() end
  -- (the menu "What would you like to do today?" too: it was there when you went in, and this window is see-through - a player's picture from
  -- Razorfen Kraul, 2026-12-26)
  Q.Today.Draw(frame, false)
  host:SetFrameLevel((frame:GetFrameLevel() or 1) + 10)
  host:Show()
  glass(frame, true)
  -- (the corner to resize it by, over what the board draws)
  if frame.grip then frame.grip:SetFrameLevel((frame:GetFrameLevel() or 1) + 60); frame.grip:Show() end
  -- (his turn is over: back to the one you're on)
  local nx = board.next and board.next.b.name or false
  if nx ~= lastNext then if RW.pick == lastNext or RW.pick == nx then RW.pick = nil end; lastNext, RW.from = nx, nil end
  dress(board)
  local size = RW.Size()
  local w = RW.Width(size)
  if frame.sizing == true then
    local now = frame:GetWidth()
    if type(now) == "number" and not Q.Secret(now) then w = max(LEAST[size], min(800, now)) end
  end
  local c = canvas
  c.w = w
  c.body:SetWidth(w)
  c:Begin()
  Q.RunOut.shown = false
  local ok, h = pcall(paint, c, w)
  if not ok then
    if geterrorhandler then geterrorhandler()(h) end
    c:Begin()
    c:Text(11, 10, w - 22, L["This page couldn't be drawn. Please report it with /bug."], 13, "bad", { wrap = true })
    h = 60
  end
  c.scroll:SetVerticalScroll(0)
  c:Finish(h)
  if frame.sizing ~= true then
    -- (one line is less than the guide may be made by hand)
    if frame.SetResizeBounds then frame:SetResizeBounds(100, 30, 800, 1600) end
    frame:SetSize(w, h)
  end
  if Q.Hub then Q.Hub.Rail() end
  return true
end
function RW.Soon(sec)
  if not (RW.shown or RG.inst) then return end
  -- (after a click: not behind a repaint that waits)
  Q.Throttle((sec or 0.2) < 0.1 and "runwinnow" or "runwin", sec or 0.2, function()
    local f = Q.Guide.Frame and Q.Guide.Frame()
    if not (f and f:IsShown()) then if Q.Tuck.On() then Q.Tuck.RunDirty() end return end
    if RW.shown and RW.On() then RW.Draw() elseif RW.shown or RW.On() then Q.Guide:Refresh() end
  end)
end
-- /qc bosses inside a dungeon: the window, wherever it went; false = not in one
function RW.Bring()
  if not RG.inst then return false end
  if Q.db.bossTracker == false then return false end
  local n = Q.char.runNotes
  if type(n) == "table" and n.inst == RG.inst then n.left = nil end
  if not RW.On() then return false end
  Q.db.guide.shown = true
  Q:ShowGuide()
  if RG.On() then P:Build() end
  Q.Guide:Refresh()
  return true
end
-- into a dungeon with the guide closed: it opens for the run, and closes again after it (as the boss bar did)
function RW.Enter(inst)
  Q.Tuck.Soon()                                  -- (tucked away: it looks different in a dungeon)
  RW.pics = nil
  lastNext = nil
  RW.Forget()
  if inst and Q.db.bossTracker ~= false and not Q.db.guide.shown and RW.On() then
    Q:ShowGuide()
    Q.char.runLent = true                       -- (kept over a /reload inside)
  elseif not inst and Q.char.runLent then
    Q.char.runLent = nil
    Q:HideGuide()
  end
end

Q:On("QC_READY", function() Q.After(4, function() if Q.char and Q.char.runLent and not RG.inst then RW.Enter(nil) end end) end)

-- ------------------------------------------------------------------ when to look again
Q:On("QC_RUN_CHANGED", function() RW.Soon(0.3) end)
Q:On("QC_QUESTS_CHANGED", function() RW.Forget(); RW.Soon(0.3) end)
Q:On("PLAYER_EQUIPMENT_CHANGED", function() RW.Forget(); RW.Soon(1) end)
Q:On("QC_PREFS_CHANGED", function() RW.Forget(); RW.Soon(0.3) end)
Q:On("GET_ITEM_INFO_RECEIVED", function() if RW.shown then Q.Throttle("runwinitems", 1, function() RW.Forget(); RW.Soon(0.05) end) end end)
-- a boss or stop picked on EverArrow's map (it says nothing about it: looked at once a second)
local was = ""
function RW.PickCheck()
  if not RW.shown then return end
  local p = RG.Picked()
  local key = p and (p.kind or "") .. (p.name or p.title or "") .. floor(p.x or 0) or ""
  if key == was then return end
  was = key
  -- (a boss picked over there is the one on the card here)
  if p and p.kind == "boss" and p.name and RW.Size() ~= "small" then RW.pick = not (board and board.next and board.next.b.name == p.name) and p.name or nil end
  RW.Soon(0.02)
end
