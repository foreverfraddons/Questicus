-- Questicus quest tracker: your quest log on the right, in Questicus' look, working with the route.
--  * each quest: level, title (difficulty colour), its objectives with progress bars (optional),
--    "ready to hand in" when done; the step of the route it's on
--  * left-click a quest: collapse / expand. Right-click: focus (the route goes there first),
--    add to / take off the route, show on the map, link in chat, abandon
--  * "+" in the title: add a quest you haven't got yet to the route (search by name)
--  * settings (cog): progress bars, levels, hide finished objectives, collapse finished quests,
--    only quests on the route, sort (route order / zone / level), width, font size, opacity, lock,
--    hide the game's own tracker
-- Kept in Q.db.tracker (look) and Q.char.focus / Q.char.forced / Q.char.trackCollapsed (per character).
local Q = Questicus
local T, D, QS, P = Q.T, Q.Data, Q.Quests, Q.Planner
local L = Q.L
local TR = {}
Q.Tracker = TR

local DEFAULTS = { on = true, bars = true, levels = true, hideDone = false, collapseDone = false, onlyRoute = false,
  sort = "route", width = 260, font = 12, alpha = 0.85, locked = false, hideBlizzard = true, maxHeight = 520 }
local function cfg()
  Q.db.tracker = Q.db.tracker or {}
  local c = Q.db.tracker
  for k, v in pairs(DEFAULTS) do if c[k] == nil then c[k] = v end end
  return c
end
TR.cfg = cfg

local frame, body
local rows = {}
TR.rows = rows

-- ------------------------------------------------------------------ helpers
local function diffColor(level)
  local lv = Q.player.level or 1
  local d = (level or lv) - lv
  if d >= 5 then return "ff4040" elseif d >= 3 then return "ff8040" elseif d >= -2 then return "ffff00"
  elseif level and level > QS.GreyLevel(lv) then return "40c040" end
  return "9d9d9d"
end
local function routeIndex()
  local idx = {}
  for i, s in ipairs(P.steps or {}) do
    for _, id in ipairs(P.StepQuests(s)) do if not idx[id] then idx[id] = i end end
  end
  return idx
end
local function objectiveParts(o)
  local have, need = o.numFulfilled, o.numRequired
  local txt = o.text or ""
  if not need then
    local a, b = txt:match("(%d+)%s*/%s*(%d+)")
    have, need = tonumber(a), tonumber(b)
  end
  return txt, have, need
end
local function zoneOf(id)
  local z = P.QuestZone and P.QuestZone(id)
  local info = z and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(z)
  return (info and info.name) or L["Other"]
end

-- ------------------------------------------------------------------ rows (a pool: headers, objective lines)
local function row(i)
  local r = rows[i]
  if r then return r end
  r = CreateFrame("Button", nil, body)
  if r.RegisterForClicks then r:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
  -- (dungeon mode: the dungeon's quests sit on a purple band)
  r.tint = r:CreateTexture(nil, "BACKGROUND")
  r.tint:SetAllPoints()
  r.tint:SetColorTexture(0.55, 0.3, 0.85, 0.14)
  r.tint:Hide()
  r.edge = r:CreateTexture(nil, "BORDER")
  r.edge:SetPoint("TOPLEFT", 0, 0)
  r.edge:SetPoint("BOTTOMLEFT", 0, 0)
  r.edge:SetWidth(2)
  r.edge:SetColorTexture(0.75, 0.45, 1, 0.9)
  r.edge:Hide()
  r.text = T.Text(r, 12, T.c.text)
  r.text:SetPoint("LEFT", 4, 0)
  r.text:SetPoint("RIGHT", -4, 0)
  r.text:SetJustifyH("LEFT")
  r.text:SetWordWrap(false)
  r.right = T.Text(r, 10, T.c.dim)
  r.right:SetPoint("RIGHT", -4, 0)
  r.bar = T.Bar(r, 100, 4)
  r.bar:SetPoint("BOTTOMLEFT", 16, 1)
  r.bar:SetPoint("BOTTOMRIGHT", -6, 1)
  r.bar:Hide()
  r:SetScript("OnClick", function(self, btn)
    local d = TR.rowData[self]
    if not (d and d.id) then return end
    if btn == "RightButton" then TR:Menu(d.id, self); return end
    if IsShiftKeyDown and IsShiftKeyDown() then TR:Link(d.id); return end
    if IsControlKeyDown and IsControlKeyDown() then TR:Focus(d.id); return end
    if IsAltKeyDown and IsAltKeyDown() then TR:Share(d.id); return end
    TR:OpenLog(d.id)
  end)
  r:SetScript("OnEnter", function(self)
    local d = TR.rowData[self]
    if not (d and d.id) then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    local tip = QS:QuestTip(d.id, nil, nil, true)
    QS.tipItems = tip.items
    for i, l in ipairs(tip) do
      if i == 1 then GameTooltip:AddLine(l, 1, 0.82, 0.3) else GameTooltip:AddLine(l, 0.9, 0.9, 0.9, true) end
    end
    local ri = routeIndex()[d.id]
    GameTooltip:AddLine(ri and L("Route step %d", ri) or L["Not on your route"], 0.6, 0.8, 1)
    GameTooltip:AddLine(L["Click: open in the quest log - Ctrl-click: focus - Shift-click: link - Alt-click: share with your group - Right-click: more"], 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  rows[i] = r
  return r
end
TR.rowData = {}

-- ------------------------------------------------------------------ the list
function TR:Refresh()
  local c = cfg()
  if not frame then return end
  if not c.on or (Q.CollectOnly and Q.CollectOnly()) then frame:Hide(); if Q.Tuck then Q.Tuck.Soon() end return end
  -- Ellesmere mode with EllesmereUI's quest tracker: that one shows your quests (Ellesmere.lua)
  if Q.Ellesmere and Q.Ellesmere.UseTheirTracker() then frame:Hide(); if Q.Tuck then Q.Tuck.Soon() end return end
  frame:Show()
  if not TR.sizing then frame:SetWidth(c.width) end
  if not (Q.Layout and Q.Layout:Active()) then Q.T.Scale(frame, c.scale or 1) end
  frame.bg:SetVertexColor(T.c.bg[1], T.c.bg[2], T.c.bg[3], (c.alpha or 1) * (T.alpha or 1))
  local ri = routeIndex()
  local list = {}
  for id, e in pairs(QS.log or {}) do
    if not (c.onlyRoute and not ri[id]) then
      list[#list + 1] = { id = id, e = e, ri = ri[id] or 999, level = e.level or (QS:Info(id) or {}).level or 0 }
    end
  end
  if c.sort == "level" then
    table.sort(list, function(a, b) return a.level < b.level or (a.level == b.level and a.id < b.id) end)
  elseif c.sort == "zone" then
    for _, q in ipairs(list) do q.zone = zoneOf(q.id) end
    table.sort(list, function(a, b) return a.zone < b.zone or (a.zone == b.zone and a.ri < b.ri) end)
  else
    table.sort(list, function(a, b) return a.ri < b.ri or (a.ri == b.ri and a.id < b.id) end)
  end
  -- dungeon mode: the dungeon's quests first, together under its name, on a purple band
  local dset = Q.Planner and Q.Planner.dset
  local dmode = Q.char.dmode and dset and next(dset) ~= nil
  local inRun = {}
  if dmode then
    local a, b = {}, {}
    for _, q in ipairs(list) do if dset[q.id] then a[#a + 1] = q; inRun[q.id] = true else b[#b + 1] = q end end
    list = a
    for _, q in ipairs(b) do list[#list + 1] = q end
  end
  -- (the guide tucked away in here: your route first)
  local n, y = 0, Q.Tuck and Q.Tuck.DrawTracker(body) or 0
  local fs = c.font
  local band = false
  local bandTop, bandBottom
  -- one purple band behind the whole dungeon group, with a solid line down its left side
  if not TR.band then
    TR.band = body:CreateTexture(nil, "BACKGROUND")
    TR.band:SetColorTexture(0.55, 0.3, 0.85, 0.14)
    -- a line down the left, along the bottom and up the right (open at the top, under the name)
    TR.bandEdge = body:CreateTexture(nil, "BORDER")
    TR.bandEdge:SetColorTexture(0.75, 0.45, 1, 0.9)
    TR.bandEdge:SetWidth(2)
    TR.bandRight = body:CreateTexture(nil, "BORDER")
    TR.bandRight:SetColorTexture(0.75, 0.45, 1, 0.9)
    TR.bandRight:SetWidth(2)
    TR.bandBottom = body:CreateTexture(nil, "BORDER")
    TR.bandBottom:SetColorTexture(0.75, 0.45, 1, 0.9)
    TR.bandBottom:SetHeight(2)
  end
  local function put(text, right, h, data, bar)
    n = n + 1
    local r = row(n)
    r.tint:Hide(); r.edge:Hide()
    TR.rowData[r] = data
    r:SetHeight(h)
    r.text:SetFont(T.FONT, data and data.header and fs or (fs - 1), "")
    r.text:SetText(text)
    r.right:SetText(right or "")
    -- (a long title ends where the number, or Spoken's button beside it, begins)
    if right and right ~= "" then r.text:SetPoint("RIGHT", r.right, "LEFT", -4, 0) else r.text:SetPoint("RIGHT", -4, 0) end
    if bar then
      r.bar:SetValue(bar)
      r.bar:Show()
    else
      r.bar:Hide()
    end
    -- Spoken (Spoken.lua): its play button on a quest's title row
    if Q.Spoken then Q.Spoken.DressRow(r, data and data.header and data.id) end
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 0, -y)
    r:SetPoint("RIGHT", 0, 0)
    r:Show()
    y = y + h
  end
  local lastZone
  local focus = (Q.Party and Q.Party.SyncFocus and Q.Party.SyncFocus()) or Q.char.focus
  -- quests you added that you don't have yet
  local added = {}
  for id, root in pairs(Q.char.forced or {}) do
    if root == id and not QS.log[id] and not QS.done[id] then added[#added + 1] = id end
  end
  local dname
  if dmode and Q.Dungeons then
    for _, e in ipairs(Q.Dungeons:List()) do if Q.Dungeons.ModeIs(e) then dname = dname or Q.Dungeons.Title(e) end end
  end
  local runN = 0
  for id in pairs(inRun) do runN = runN + 1 end
  local wasRun
  -- the dungeon's heading, with the way out of dungeon mode on its right (hidden at the end when nobody drew it: hiding it with
  -- each repaint would lose the click you're making)
  local headed = false
  local function dungeonHead()
    put("|T" .. Q.MEDIA .. "i_dungeon:13|t " .. Q.Color("c08cff", dname or L["Dungeon"]) ..
      (runN > 0 and "  " .. Q.Color(T.HEX.dim, runN == 1 and L["1 quest"] or L("%d quests", runN)) or ""), nil, math.max(fs + 8, 20), nil)
    local r, b = rows[n], TR.leave
    if not b then
      b = T.Button(body, "Leave", 50, 16)
      b.tip = "Leave dungeon mode"
      b:SetScript("OnClick", function() Q.Dungeons.LeaveMode() end)
      TR.leave = b
    end
    Q.Guide.Snug(b, 40)
    b:ClearAllPoints(); b:SetPoint("RIGHT", r, "RIGHT", -4, 0)
    b:SetFrameLevel(r:GetFrameLevel() + 3)
    b:Show(); headed = true
    r.text:SetPoint("RIGHT", b, "LEFT", -6, 0)
  end
  -- (none of its quests in your log yet)
  if dmode and runN == 0 then dungeonHead(); y = y + 6 end
  for _, q in ipairs(list) do
    local id, e = q.id, q.e
    -- headings between the dungeon's quests and the rest
    if dmode and inRun[id] and wasRun == nil then
      band = true
      bandTop = y
      dungeonHead()
      wasRun = true
    elseif dmode and not inRun[id] and wasRun ~= false then
      band = false
      if wasRun then bandBottom = y; y = y + 6 end
      put(Q.Color(T.HEX.dim, L["Other quests"]), nil, fs + 6, nil)
      wasRun = false
    end
    if c.sort == "zone" and q.zone ~= lastZone and not (dmode and inRun[id]) then
      lastZone = q.zone
      put(Q.Color(T.HEX.dim, q.zone), nil, fs + 6, nil)
    end
    local col = diffColor(q.level)
    local title = (c.levels and ("[" .. q.level .. "] ") or "") .. (e.title or L("Quest %d", id))
    local mark = (focus == id) and Q.Color(T.HEX.gold, "> ") or ""
    local right = e.complete and Q.Color(T.HEX.good, L["done"]) or (q.ri < 999 and ("#" .. q.ri) or "")
    put(mark .. Q.Color(col, title), right, fs + 6, { id = id, header = true })
    local folded = (Q.char.trackCollapsed and Q.char.trackCollapsed[id]) or (c.collapseDone and e.complete)
    if not folded then
      if e.complete then
        put("   " .. Q.Color(T.HEX.good, L["Ready to hand in"]), nil, fs + 3, { id = id })
      else
        for _, o in ipairs(e.objectives or {}) do
          if not (c.hideDone and o.finished) then
            local txt, have, need = objectiveParts(o)
            local colr = o.finished and T.HEX.good or T.HEX.white
            local p = (need and need > 0 and have) and (have / need) or (o.finished and 1 or nil)
            put("   " .. Q.Color(o.finished and T.HEX.dim or colr, txt), nil, fs + ((c.bars and p) and 8 or 3), { id = id },
              (c.bars and p) and p or nil)
          end
        end
      end
    end
    -- (a gap between quests; on the dungeon's band a thin tinted one, so the band stays whole)
    y = y + 3
  end
  if band then bandBottom = y end
  band = false
  for _, t in ipairs({ TR.band, TR.bandEdge, TR.bandRight, TR.bandBottom }) do t:ClearAllPoints(); t:SetShown(bandTop ~= nil and bandBottom ~= nil) end
  if bandTop and bandBottom then
    TR.band:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -bandTop)
    TR.band:SetPoint("BOTTOMRIGHT", body, "TOPRIGHT", 0, -bandBottom)
    TR.bandEdge:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -bandTop)
    TR.bandEdge:SetPoint("BOTTOMLEFT", body, "TOPLEFT", 0, -bandBottom)
    TR.bandRight:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, -bandTop)
    TR.bandRight:SetPoint("BOTTOMRIGHT", body, "TOPRIGHT", 0, -bandBottom)
    TR.bandBottom:SetPoint("BOTTOMLEFT", body, "TOPLEFT", 0, -bandBottom)
    TR.bandBottom:SetPoint("BOTTOMRIGHT", body, "TOPRIGHT", 0, -bandBottom)
  end
  if #added > 0 then
    put(Q.Color(T.HEX.dim, L["Added to your route"]), nil, fs + 6, nil)
    for _, id in ipairs(added) do
      local info = QS:Info(id)
      local q = D:Quest(id)
      put("  " .. Q.Color(T.HEX.gold, (info and info.title) or (q and q[1]) or L("Quest %d", id)), "#" .. (ri[id] or "?"), fs + 4, { id = id, header = true })
    end
  end
  if TR.leave and not headed then TR.leave:Hide() end
  if n == 0 or headed and n == 1 then put(Q.Color(T.HEX.dim, L["No quests in your log"]), nil, fs + 6, nil) end
  for i = n + 1, #rows do rows[i]:Hide(); TR.rowData[rows[i]] = nil end
  body:SetHeight(math.max(1, y))
  -- folded: just the title bar. A size you dragged stays (the list scrolls); else it fits the list
  local h
  if c.collapsed then h = 28
  elseif c.height then h = c.height
  else h = math.min(c.maxHeight, 30 + y + 6) end
  TR:AnchorScroll(c.collapsed)
  frame.scroll:SetShown(not c.collapsed)
  frame.back:SetShown(c.collapsed and Q.Tuck ~= nil and Q.Tuck.InTracker() or false)
  frame.grip:SetShown(not c.collapsed and not c.locked)
  frame.collapse.t:SetTexture(c.collapsed and "Interface\\Buttons\\Arrow-Down-Up" or "Interface\\Buttons\\Arrow-Up-Up")
  if not TR.sizing and not TR.moving then
    TR:PinTop()
    frame:SetHeight(h)
  end
  frame.title:SetText(Q.Color(T.HEX.accent, L["Quests"]) .. Q.Color(T.HEX.dim, ("  %d/%d"):format(QS.logCount or 0, QS.MaxLog())) ..
    (focus and Q.Color(T.HEX.gold, L["  focus"]) or ""))
  frame.scroll:SetVerticalScroll(math.min(frame.scroll:GetVerticalScroll() or 0, math.max(0, y - (h - 36))))
  TR:Thumb()
end

-- the list's scroll frame: anchored to the window's corners while open; folded (a 28 px window) it hangs from the title
-- bar with a height of its own instead - anchored to the corners it would be -6 px high, and a scroll frame whose
-- size went negative showed nothing after unfolding until a /reload (user 2026-12-19: "If you collapse tracker and re
-- open it, you have to reload so you can see your quests")
function TR:AnchorScroll(folded)
  local sc = frame and frame.scroll
  if not sc or TR.scrollFolded == (folded and true or false) then return end
  TR.scrollFolded = folded and true or false
  sc:ClearAllPoints()
  if folded then
    sc:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -28)
    sc:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -6, -28)
    sc:SetHeight(1)
  else
    sc:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -28)
    sc:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 6)
    -- (the list again from the top, and the scroll frame told its child's size again)
    sc:SetVerticalScroll(0)
    if sc.UpdateScrollChildRect then sc:UpdateScrollChildRect() end
  end
end

-- hold the window by its top right corner, so folding, unfolding or the list growing changes only
-- the bottom edge (the title bar stays where you put it)
function TR:PinTop()
  if not frame then return end
  local top, right = frame:GetTop(), frame:GetRight()
  local ut, ur = UIParent:GetTop(), UIParent:GetRight()
  if not (top and right and ut and ur) then return end
  local s1, s2 = frame:GetEffectiveScale() or 1, UIParent:GetEffectiveScale() or 1
  -- (offsets in the tracker's own scale: it can be made bigger or smaller in the layout mode)
  local x = right - ur * s2 / s1
  local y = top - ut * s2 / s1
  frame:ClearAllPoints()
  frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", x, y)
  cfg().at = { "TOPRIGHT", x, y }
end

-- the scroll bar: a slim thumb on the right when the list is longer than the window
function TR:Thumb()
  if not frame then return end
  local sc = frame.scroll
  local view, total = sc:GetHeight() or 0, body:GetHeight() or 0
  if cfg().collapsed or total <= view + 2 or view <= 0 then frame.thumb:Hide(); return end
  local th = math.max(16, view * view / total)
  local pos = (sc:GetVerticalScroll() or 0) / math.max(1, total - view)
  frame.thumb:SetHeight(th)
  frame.thumb:ClearAllPoints()
  frame.thumb:SetPoint("TOPRIGHT", sc, "TOPRIGHT", 3, -pos * (view - th))
  frame.thumb:Show()
end

-- ------------------------------------------------------------------ actions
function TR:Fold(id)
  Q.char.trackCollapsed = Q.char.trackCollapsed or {}
  Q.char.trackCollapsed[id] = not Q.char.trackCollapsed[id] or nil
  TR:Refresh()
end
-- the quest in the game's quest log (the map's quest details on the modern UI, else the old log)
function TR:OpenLog(id)
  if not QS.log[id] then TR:ShowOnMap(id); return end
  -- (not QuestMapFrame_OpenToQuestDetails: called from an addon it taints the quest's details, and their Share
  -- button is then blocked. The map at the quest's zone with the quest selected; its title opens the details)
  if QuestMapFrame and WorldMapFrame then
    if C_QuestLog and C_QuestLog.SetSelectedQuest then pcall(C_QuestLog.SetSelectedQuest, id) end
    local z = (GetQuestUiMapID and GetQuestUiMapID(id)) or (P.QuestZone and P.QuestZone(id))
    if not WorldMapFrame:IsShown() and ToggleWorldMap then pcall(ToggleWorldMap) end
    if z and z ~= 0 and WorldMapFrame.SetMapID then pcall(WorldMapFrame.SetMapID, WorldMapFrame, z) end
    return
  end
  local idx = (C_QuestLog and C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(id))
    or (GetQuestLogIndexByID and GetQuestLogIndexByID(id))
  if idx and idx > 0 then
    if QuestLogFrame and ShowUIPanel and not QuestLogFrame:IsShown() then pcall(ShowUIPanel, QuestLogFrame) end
    if QuestLog_SetSelection then pcall(QuestLog_SetSelection, idx)
    elseif SelectQuestLogEntry then pcall(SelectQuestLogEntry, idx) end
    if QuestLog_Update then pcall(QuestLog_Update) end
    if QuestLogFrame then return end
  end
  if ToggleQuestLog then pcall(ToggleQuestLog) end
end
function TR:Focus(id)
  local S = Q.Party
  -- following a party leader: the leader's order goes first, so a focus asks the leader (Party.lua)
  if S and Q.char.focus ~= id and S.Asks and S.Asks() then
    if S.SyncFocus() == id then S.EndFocus() else S.RequestFocus(id) end
    return
  end
  -- leading and helping a member with their focus: your own pick ends that
  if S and S.helpFocus then S.EndHelp(true) end
  -- (grinding: a quest you pick means quests again - also the one that was your focus before)
  local ground = Q.Grind and Q.Grind.On() ~= nil
  if ground then Q.Grind.Stop() end
  if Q.char.focus == id and not ground then Q.char.focus = nil; Q:Print(L["focus off - back to the normal route"])
  -- (a "Do this next" from the guide's menu gives way: your latest pick wins)
  else
    Q.char.focus = id; wipe(P.prefer)
    if Q.char.farm then Q.char.farm = nil; Q:Print(L["Your farm ends here: the route follows what you picked now."]) end
    local i = QS:Info(id)
    if P.Paused and P.Paused() then
      -- (the route paused: a quest you watch becomes the focused (super-tracked) one, so EverArrow leads you
      -- there now; the route puts it first when you go on. Like Questicus Maps' quest icons: never in a fight
      -- (Blizzard's code answering it would run as Questicus'), and a quest you don't watch is left so - the
      -- game watches before it super-tracks, and watching it from here taints the objective tracker)
      local QL = C_QuestLog
      local watched = QS.log[id] and QL and QL.GetQuestWatchType and QL.GetQuestWatchType(id) ~= nil
      if watched and C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then
        if InCombatLockdown and InCombatLockdown() then TR.superTrackAfter = id   -- (after the fight: below)
        else TR.superTrackAfter = nil; pcall(C_SuperTrack.SetSuperTrackedQuestID, id) end
        Q:Print(L["focus: "] .. ((i and i.title) or id) .. L[" - the route is paused: EverArrow leads you there now, and the route goes there first when you go on"])
      else
        Q:Print(L["focus: "] .. ((i and i.title) or id) .. L[" - the route is paused: track it in your quest log and EverArrow leads you there; the route goes there first when you go on"])
      end
    else
      Q:Print(L["focus: "] .. ((i and i.title) or id) .. L[" - the route goes there first"])
    end
    -- (too low to pick it up: nothing can put it first yet - say so)
    local lv = Q.player.level or 1
    if i and not QS.log[id] and (i.min or 0) > lv then
      Q:Print(L("You can pick it up from level %d - until then the route levels you up.", i.min))
    end
  end
  P:BuildAsync()
  TR:Refresh()
end
-- (a focus picked in a fight while paused: super-tracked once the fight is over, if it's still the focus and
-- the route still paused)
Q:On("PLAYER_REGEN_ENABLED", function()
  local id = TR.superTrackAfter
  TR.superTrackAfter = nil
  if id and Q.char.focus == id and P.Paused and P.Paused() and C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then
    pcall(C_SuperTrack.SetSuperTrackedQuestID, id)
  end
end)
-- add / remove a quest; adding also adds the earlier chain quests it needs (Q.char.forced[q] = the quest
-- you picked, so taking it off takes its chain off too)
function TR:Force(id, on)
  Q.char.forced = Q.char.forced or {}
  if on then
    for q in pairs(P.NeedChain(id)) do
      if not Q.char.forced[q] then Q.char.forced[q] = id end
      Q.char.skipped[q] = nil
    end
    Q.char.forced[id] = id
    -- (at the level 60 menu nothing is routed until you pick something: this is a pick)
    if Q.Today and Q.Today.On() then TR:Focus(id); return end
  else
    local root = Q.char.forced[id] or id
    for q, r in pairs(Q.char.forced) do if q == id or r == root then Q.char.forced[q] = nil end end
  end
  P:BuildAsync()
  TR:Refresh()
end
function TR:Link(id)
  local e = QS.log[id]
  local link = GetQuestLink and GetQuestLink(id)
  if not link then link = ("|cffffff00|Hquest:%d:%d|h[%s]|h|r"):format(id, (e and e.level) or 0, (e and e.title) or L("Quest %d", id)) end
  if ChatEdit_InsertLink then ChatEdit_InsertLink(link) elseif ChatFrameUtil and ChatFrameUtil.InsertLink then ChatFrameUtil.InsertLink(link) end
end
-- share the quest with your party (the quest log's Share button)
function TR:Share(id)
  if not QS.log[id] then Q:Print(L["That quest isn't in your log."]); return end
  if not (IsInGroup and IsInGroup()) then Q:Print(L["You're not in a group - nobody to share it with."]); return end
  if C_QuestLog and C_QuestLog.IsPushableQuest and not C_QuestLog.IsPushableQuest(id) then
    Q:Print(L["This quest can't be shared."])
    return
  end
  -- (the game only lets its own Share button share a quest: QuestLogPushQuest called from an addon is blocked
  -- and taints the quest's page - never call it from Questicus)
  TR:OpenLog(id)
  Q:Print(L["To share it: click the quest in the quest log, then Share."])
end
function TR:ShowOnMap(id)
  local z = P.QuestZone and P.QuestZone(id)
  if not (WorldMapFrame and z) then return end
  if not WorldMapFrame:IsShown() and ToggleWorldMap then ToggleWorldMap() end
  if WorldMapFrame.SetMapID then pcall(WorldMapFrame.SetMapID, WorldMapFrame, z) end
end
function TR:Abandon(id)
  if C_QuestLog and C_QuestLog.SetSelectedQuest and C_QuestLog.SetAbandonQuest and C_QuestLog.AbandonQuest then
    C_QuestLog.SetSelectedQuest(id); C_QuestLog.SetAbandonQuest(); C_QuestLog.AbandonQuest()
  end
end

-- right-click menu (Questicus' own, like the guide's)
local menu
local menuBtns = {}
function TR:Menu(id, anchor)
  if not menu then
    menu = CreateFrame("Frame", "QuesticusTrackerMenu", UIParent)
    menu:SetFrameStrata("DIALOG")
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    T.RFill(menu, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.98 }, 6)
    T.Border(menu, T.c.line, 6)
    menu.title = T.Text(menu, 11, T.c.gold)
    menu.title:SetPoint("TOPLEFT", 8, -7)
    menu.title:SetPoint("RIGHT", -8, 0)
    menu.title:SetWordWrap(false)
    local away = 0
    menu:SetScript("OnUpdate", function(self, el)
      if self:IsMouseOver() or (TR.menuAnchor and TR.menuAnchor:IsMouseOver()) then away = 0 return end
      away = away + el
      if away > 1.2 then self:Hide() end
    end)
    if UISpecialFrames then table.insert(UISpecialFrames, "QuesticusTrackerMenu") end
  end
  local inLog = QS.log[id] ~= nil
  local items = {}
  local function add(text, fn) items[#items + 1] = { L[text], fn } end
  local S = Q.Party
  local asks = S and S.Asks and S.Asks() and Q.char.focus ~= id
  if asks then
    add(S.SyncFocus() == id and "Stop focusing" or "Ask the leader to focus this", function() TR:Focus(id) end)
  else
    add(Q.char.focus == id and not (Q.Grind and Q.Grind.On()) and "Stop focusing" or "Focus (go here first)", function() TR:Focus(id) end)
  end
  local forced = Q.char.forced and Q.char.forced[id]
  if forced then add(L["Take off my route"], function() TR:Force(id, false) end)
  else add(L["Add to my route"], function() TR:Force(id, true) end) end
  if Q.char.skipped[id] then add(L["Back on the route"], function() Q.char.skipped[id] = nil; QS:BuildPool(); P:BuildAsync() end)
  else add(L["Skip (leave off the route)"], function() if P.SkipQuest then P:SkipQuest(id) end end) end
  if inLog then add(L["Open in the quest log"], function() TR:OpenLog(id) end) end
  add(L["Fold / unfold"], function() TR:Fold(id) end)
  add(L["Show on map"], function() TR:ShowOnMap(id) end)
  add(L["Link in chat"], function() TR:Link(id) end)
  if inLog and IsInGroup and IsInGroup() then add(L["Share with group"], function() TR:Share(id) end) end
  add(L["Wowhead link"], function() TR:Wowhead(id) end)
  if inLog then add(L["Abandon"], function() TR:Abandon(id) end) end
  local i = QS:Info(id)
  menu.title:SetText((i and i.title) or (QS.log[id] and QS.log[id].title) or L("Quest %d", id))
  for k, it in ipairs(items) do
    local b = menuBtns[k]
    if not b then b = T.Button(menu, "", 176, 20); menuBtns[k] = b end
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", 6, -24 - (k - 1) * 22)
    b:SetText(it[1])
    b:SetScript("OnClick", function() menu:Hide(); it[2]() end)
    b:Show()
  end
  for k = #items + 1, #menuBtns do menuBtns[k]:Hide() end
  menu:SetSize(188, 30 + #items * 22)
  menu:ClearAllPoints()
  menu:SetPoint("TOPRIGHT", anchor or UIParent, "TOPLEFT", -4, 0)
  TR.menuAnchor = anchor
  menu:Show()
  return items
end

-- ------------------------------------------------------------------ wowhead link (copy box)
local wh
function TR:Wowhead(id)
  local url = "https://www.wowhead.com/classic/quest=" .. id
  if not wh then
    wh = T.Window("QuesticusWowhead", 380, 96, "Wowhead link", nil)
    wh:SetFrameStrata("DIALOG")
    wh.what = T.Text(wh, 11, T.c.dim)
    wh.what:SetPoint("TOPLEFT", 14, -32)
    wh.what:SetPoint("RIGHT", -14, 0)
    wh.what:SetWordWrap(false)
    local box = CreateFrame("Frame", nil, wh)
    box:SetPoint("TOPLEFT", 12, -50)
    box:SetPoint("RIGHT", -12, 0)
    box:SetHeight(24)
    T.RFill(box, { T.c.bg[1] * 0.6, T.c.bg[2] * 0.6, T.c.bg[3] * 0.6, 1 }, 4)
    T.Border(box, T.c.line, 4)
    wh.input = CreateFrame("EditBox", nil, box)
    wh.input:SetAutoFocus(true)
    wh.input:SetFontObject(ChatFontNormal)
    wh.input:SetPoint("TOPLEFT", 6, -4)
    wh.input:SetPoint("BOTTOMRIGHT", -6, 4)
    wh.input:SetScript("OnEscapePressed", function() wh:Hide() end)
    wh.input:SetScript("OnEnterPressed", function() wh:Hide() end)
    -- (keep the link as it is: typing puts it back, so it's always whole to copy)
    wh.input:SetScript("OnTextChanged", function(self, user)
      if user and wh.url then self:SetText(wh.url); self:HighlightText() end
    end)
    if UISpecialFrames then table.insert(UISpecialFrames, "QuesticusWowhead") end
  end
  local i = QS:Info(id)
  wh.url = url
  wh.what:SetText(((i and i.title) or L("Quest %d", id)) .. "  -  " .. L["Ctrl-C to copy"])
  wh:Show()
  wh.input:SetText(url)
  wh.input:SetFocus()
  wh.input:HighlightText()
end

-- ------------------------------------------------------------------ add a quest (search)
local search
function TR:Search()
  if not search then
    search = T.Window("QuesticusTrackerAdd", 320, 300, "Add a quest to your route", nil)
    search.box = CreateFrame("EditBox", nil, search)
    search.box:SetSize(290, 22)
    search.box:SetPoint("TOPLEFT", 14, -34)
    search.box:SetAutoFocus(true)
    search.box:SetFontObject(ChatFontNormal)
    T.RFill(search.box, { T.c.bg[1] * 0.6, T.c.bg[2] * 0.6, T.c.bg[3] * 0.6, 1 }, 4)
    search.box:SetTextInsets(6, 6, 0, 0)
    search.box:SetScript("OnEscapePressed", function() search:Hide() end)
    search.box:SetScript("OnTextChanged", function() Q.Throttle("trsearch", 0.25, function() TR:SearchResults() end) end)
    search.results = {}
  end
  if Q.Bosses then Q.Bosses.Front(search) else search:Show() end
  search.box:SetText("")
  TR:SearchResults()
  return search
end
function TR:SearchResults(text)
  local q = (text or (search and search.box:GetText()) or ""):lower()
  local found = {}
  if #q >= 3 then
    for _, id in ipairs(QS.pool or {}) do
      local info = QS:Info(id)
      if info and not QS.done[id] and not QS.log[id] and info.title:lower():find(q, 1, true) then
        found[#found + 1] = info
        if #found >= 10 then break end
      end
    end
  end
  for i, info in ipairs(found) do
    local b = search and search.results[i]
    if search and not b then b = T.Button(search, "", 290, 20); search.results[i] = b end
    if b then
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", 14, -62 - (i - 1) * 22)
      b:SetText(("[%d] %s"):format(info.level, info.title))
      b:SetScript("OnClick", function() TR:Force(info.id, true); Q:Print(L["added to your route: "] .. info.title); search:Hide() end)
      b:Show()
    end
  end
  if search then for i = #found + 1, #search.results do search.results[i]:Hide() end end
  return found
end

-- ------------------------------------------------------------------ settings
local opt
function TR:Settings()
  if not opt then
    opt = T.Window("QuesticusTrackerOptions", 300, 420, "Quest tracker", nil)
    local y = -34
    local function check(text, key, tip)
      local b = T.Check(opt, text, function() return cfg()[key] end, function(v) cfg()[key] = v; TR:ApplyBlizzard(); TR:Refresh() end, tip)
      b:SetPoint("TOPLEFT", 14, y)
      y = y - 24
      return b
    end
    check("Show the tracker", "on")
    check("Progress bars", "bars", "A bar under each objective with a count (8/10).")
    check("Quest levels", "levels")
    check("Hide finished objectives", "hideDone")
    check("Fold quests that are done", "collapseDone")
    check("Only quests on my route", "onlyRoute")
    check("Hide the game's own tracker", "hideBlizzard")
    check("Lock in place", "locked")
    local lbl = T.Text(opt, 11, T.c.dim); lbl:SetPoint("TOPLEFT", 14, y - 2); lbl:SetText(L["Order"]); y = y - 18
    local seg = T.Segments(opt, { { "route", "Route" }, { "zone", "Zone" }, { "level", "Level" } },
      function() return cfg().sort end, function(v) cfg().sort = v; TR:Refresh() end, 80)
    seg:SetPoint("TOPLEFT", 14, y); y = y - 30
    local function stepper(text, key, step, lo, hi)
      local l = T.Text(opt, 11, T.c.dim); l:SetPoint("TOPLEFT", 14, y - 4)
      local function upd() l:SetText(("%s: %s"):format(L[text], tostring(cfg()[key]))) end
      upd()
      local minus = T.Button(opt, "-", 24, 18); minus:SetPoint("TOPLEFT", 180, y)
      local plus = T.Button(opt, "+", 24, 18); plus:SetPoint("LEFT", minus, "RIGHT", 6, 0)
      minus:SetScript("OnClick", function() cfg()[key] = math.max(lo, cfg()[key] - step); upd(); TR:Refresh() end)
      plus:SetScript("OnClick", function() cfg()[key] = math.min(hi, cfg()[key] + step); upd(); TR:Refresh() end)
      y = y - 24
    end
    stepper("Width", "width", 20, 180, 420)
    stepper("Font size", "font", 1, 9, 16)
    stepper("Background", "alpha", 0.1, 0.1, 1)
    stepper("Max height", "maxHeight", 40, 200, 900)
  end
  if Q.Bosses then Q.Bosses.Front(opt) else opt:Show() end
end

-- the game's own objective tracker (out of combat only: it's part of the protected UI layout)
function TR:ApplyBlizzard()
  local theirs = Q.Ellesmere and Q.Ellesmere.UseTheirTracker()
  local hide = (cfg().on and cfg().hideBlizzard and not theirs and not (Q.CollectOnly and Q.CollectOnly())) and true or false
  -- EllesmereUI's quest tracker drives the game's tracker (or its own) and shows it again on every visibility
  -- pass - combat start and end among them - so Questicus hiding it fought it: the quest list popped up under and
  -- over Questicus' tracker at every fight. It has a way to ask it to stay hidden (combat-safe: it fades it in a
  -- fight and hides it after): that, instead of hiding the frame ourselves.
  if type(_G._EQT_SetSuppressed) == "function" then
    if hide ~= TR.eqtSuppressed then
      local ok = pcall(_G._EQT_SetSuppressed, "Questicus", hide)
      if ok then TR.eqtSuppressed = hide end
    end
    -- (EllesmereUI's tracker switched off in its own options, or its tracker part never started: nothing of it
    -- hides the game's tracker then - a moment on, still on screen out of combat, Questicus hides it once itself,
    -- with no hook: a working EllesmereUI tracker has hidden it by then, so the two never fight)
    if hide then
      Q.After(0.5, function()
        local f = ObjectiveTrackerFrame
        -- (also when the call failed: then nothing of EllesmereUI hides it either)
        if not f or not TR.lastHide or (InCombatLockdown and InCombatLockdown()) then return end
        if f:IsShown() and (f:GetAlpha() or 1) > 0 and f:IsVisible() then
          if pcall(f.Hide, f) then TR.hidBlizzard = true end
        end
      end)
    else
      -- (a tracker Questicus hid itself above comes back once it's no longer wanted hidden; out of combat only -
      -- PLAYER_REGEN_ENABLED runs this again)
      local f = ObjectiveTrackerFrame
      if TR.hidBlizzard and f and not f:IsShown() and not (InCombatLockdown and InCombatLockdown()) then
        TR.hidBlizzard = nil
        f:Show()
      end
    end
    TR.lastHide = hide
    return
  end
  local f = ObjectiveTrackerFrame or WatchFrame
  if not f or (InCombatLockdown and InCombatLockdown()) then return end
  if hide then
    if not TR.hooked and f.HookScript then
      TR.hooked = true
      f:HookScript("OnShow", function(s)
        -- (EllesmereUI's quest tracker turned up later: it does the hiding - see above; collection mode wants it back)
        if type(_G._EQT_SetSuppressed) == "function" then return end
        if cfg().on and cfg().hideBlizzard and not (Q.Ellesmere and Q.Ellesmere.UseTheirTracker())
          and not (Q.CollectOnly and Q.CollectOnly())
          and not (InCombatLockdown and InCombatLockdown()) then s:Hide() end
      end)
    end
    f:Hide()
    TR.hidBlizzard = true
  elseif TR.hidBlizzard and not f:IsShown() then
    -- (only a tracker Questicus hid comes back: EllesmereUI's tracker or another addon may hide it on purpose)
    TR.hidBlizzard = nil
    f:Show()
  end
end

-- ------------------------------------------------------------------ build
function TR:Build()
  if frame then return end
  local c = cfg()
  frame = T.Window("QuesticusTracker", c.width, 200, "Quests", c)
  Q.T.Scale(frame, c.scale or 1)
  frame.close:Hide()
  if not c.at then frame:ClearAllPoints(); frame:SetPoint("RIGHT", UIParent, "RIGHT", -40, 60) end
  -- buttons in the title: add a quest, settings, fold all
  local function tbtn(icon, tip, fn, prev)
    local b = CreateFrame("Button", nil, frame.bar)
    b:SetSize(18, 18)
    b:SetPoint("RIGHT", prev or frame.bar, prev and "LEFT" or "RIGHT", prev and -2 or -6, 0)
    b.t = b:CreateTexture(nil, "OVERLAY"); b.t:SetSize(14, 14); b.t:SetPoint("CENTER"); b.t:SetTexture(icon)
    b.t:SetAlpha(0.75)
    b:SetScript("OnClick", fn)
    b:SetScript("OnEnter", function(s) s.t:SetAlpha(1); GameTooltip:SetOwner(s, "ANCHOR_BOTTOM"); GameTooltip:AddLine(L[tip], 1, 1, 1); GameTooltip:Show() end)
    b:SetScript("OnLeave", function(s) s.t:SetAlpha(0.75); GameTooltip:Hide() end)
    return b
  end
  -- fold the whole tracker to its title bar (far right; the title bar stays put)
  frame.collapse = tbtn("Interface\\Buttons\\Arrow-Up-Up", "Fold the tracker (just the title) / open it", function()
    c.collapsed = not c.collapsed or nil
    TR:Refresh()
    -- (open again: once more a moment later, when the window has its new size - the list is laid out in it)
    if not c.collapsed and Q.After then Q.After(0.05, function() TR:Refresh() end) end
  end)
  frame.cog = tbtn("Interface\\Icons\\Trade_Engineering", "Tracker settings", function() TR:Settings() end, frame.collapse)
  frame.add = tbtn("Interface\\PaperDollInfoFrame\\Character-Plus", "Add a quest to your route", function() TR:Search() end, frame.cog)
  frame.fold = tbtn("Interface\\Buttons\\UI-MinusButton-Up", "Fold / unfold all quests", function()
    Q.char.trackCollapsed = Q.char.trackCollapsed or {}
    local any = next(Q.char.trackCollapsed) ~= nil
    wipe(Q.char.trackCollapsed)
    if not any then for id in pairs(QS.log) do Q.char.trackCollapsed[id] = true end end
    TR:Refresh()
  end, frame.add)
  -- (folded with the guide tucked away in it: the way back)
  frame.back = tbtn(Q.MEDIA .. "icon", "Bring the guide back", function() GameTooltip:Hide(); Q:ShowGuide() end, frame.fold)
  frame.back:Hide()
  local sc = CreateFrame("ScrollFrame", nil, frame)
  sc:SetPoint("TOPLEFT", 6, -28)
  sc:SetPoint("BOTTOMRIGHT", -6, 6)
  TR.scrollFolded = false
  body = CreateFrame("Frame", nil, sc)
  body:SetSize(c.width - 12, 1)
  sc:SetScrollChild(body)
  if sc.EnableMouseWheel then sc:EnableMouseWheel(true) end
  sc:SetScript("OnMouseWheel", function(self, d)
    local max = math.max(0, (body:GetHeight() or 0) - (self:GetHeight() or 0))
    self:SetVerticalScroll(math.max(0, math.min(max, (self:GetVerticalScroll() or 0) - d * 30)))
    TR:Thumb()
  end)
  frame.scroll = sc
  frame.bar:HookScript("OnDragStart", function() TR.moving = true end)
  frame.bar:HookScript("OnDragStop", function() TR.moving = nil; TR:PinTop() end)
  frame.thumb = frame:CreateTexture(nil, "OVERLAY")
  frame.thumb:SetWidth(3)
  frame.thumb:SetTexture("Interface\\Buttons\\WHITE8x8")
  frame.thumb:SetVertexColor(T.c.line[1], T.c.line[2], T.c.line[3], 0.9)
  frame.thumb:Hide()
  -- resize from the bottom-right corner (the list scrolls when it doesn't fit); right-click: fit the list
  frame:SetResizable(true)
  if frame.SetResizeBounds then frame:SetResizeBounds(180, 80, 600, 1000)
  elseif frame.SetMinResize then frame:SetMinResize(180, 80); frame:SetMaxResize(600, 1000) end
  local grip = CreateFrame("Button", nil, frame)
  grip:SetSize(14, 14)
  grip:SetPoint("BOTTOMRIGHT", -2, 2)
  grip:SetFrameLevel((frame:GetFrameLevel() or 1) + 10)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  grip:RegisterForClicks("RightButtonUp")
  grip:SetScript("OnMouseDown", function(_, btn)
    if btn == "LeftButton" and not c.locked and not (InCombatLockdown and InCombatLockdown()) then
      TR.sizing = true
      frame:StartSizing("BOTTOMRIGHT")
    end
  end)
  grip:SetScript("OnMouseUp", function(_, btn)
    if btn ~= "LeftButton" or TR.sizing ~= true then return end
    TR.sizing = nil
    frame:StopMovingOrSizing()
    c.width = math.floor((frame:GetWidth() or c.width) + 0.5)
    c.height = math.floor((frame:GetHeight() or 200) + 0.5)
    local pt, _, _, x, yy = frame:GetPoint()
    c.at = { pt, x, yy }
    TR:Refresh()
  end)
  grip:SetScript("OnClick", function() c.height = nil; TR:Refresh() end)
  grip:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(L["Drag to resize"], 1, 1, 1)
    GameTooltip:AddLine(L["Right-click: fit the list again"], 0.7, 0.7, 0.7)
    GameTooltip:Show()
  end)
  grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
  frame.grip = grip
  frame:HookScript("OnSizeChanged", function()
    body:SetWidth(math.max(50, (frame:GetWidth() or c.width) - 12))
    TR:Thumb()
  end)
end

local function refresh() Q.Throttle("tracker", 0.2, function() TR:Refresh() end) end
Q:On("QC_READY", function()
  TR:Build()
  TR:ApplyBlizzard()
  TR:Refresh()
end)
Q:On("QC_QUESTS_CHANGED", refresh)
Q:On("QC_PLAN_UPDATED", refresh)
Q:On("QUEST_LOG_UPDATE", refresh)
Q:On("PLAYER_REGEN_ENABLED", function() TR:ApplyBlizzard() end)
-- a focused / added quest you've handed in is done with
Q:On("QUEST_TURNED_IN", function(id)
  if id and Q.char.focus == id then Q.char.focus = nil end
  if id and Q.char.forced then Q.char.forced[id] = nil end
end)
Q:On("QUEST_REMOVED", function(id)
  if not id or Q.char.focus ~= id then return end
  -- (the log is read again a moment later: is it really gone?)
  Q.After(0.6, function()
    if Q.char.focus == id and not QS.log[id] then Q.char.focus = nil; P:BuildAsync(); TR:Refresh() end
  end)
end)

Q:Command("tracker", "the quest tracker: /qc tracker (show / hide), /qc tracker options", function(arg)
  if arg == "options" or arg == "settings" then TR:Settings(); return end
  cfg().on = not cfg().on
  TR:ApplyBlizzard()
  TR:Refresh()
end)

-- a new look (Options > Look): the list again in the new colours
Q:On("QC_LOOK", function() if TR.Refresh then TR:Refresh() end end)
