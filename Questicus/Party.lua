-- Questicus party sync: follow the party leader's route.
-- Joining a group whose leader runs Questicus asks whether you want to follow the leader's route. Yes:
-- the leader's Questicus sends its route (the quests, in order) to the group in addon messages (nothing
-- shows in chat) every time it changes, and your route takes the leader's quests in the leader's order -
-- whatever their level or your own settings (zone first, unguided, level range, speed cut). Your own
-- quests that aren't on the leader's route wait until the leader's steps are done. Things only you can
-- do (a quest you already did, one the leader has and you can't take yet) simply drop out.
--  * Options > Questing "Ask to follow the party leader's route" (on) - off: no question, no syncing.
--  * Leaving the group, the leader leaving or handing the lead over ends it (a new leader asks again).
--  * /qc sync: follow / stop following now.
local Q = Questicus
local L = Q.L
local P = Q.Planner
local QS = Q.Quests
local S = {}
Q.Party = S

local PREFIX = "QuesticusP"
local D = Q.Data
local MAX_KEYS = 60              -- steps of the leader's route that are sent
local CHUNK = 230                -- characters of route per message (an addon message holds 255)

local function now() return GetTime and GetTime() or 0 end
local function cfg() return Q.prefs end
local function askOn() return cfg() and cfg().partySync ~= false end

-- a player's name as UnitName gives it: addon messages come from "Name-Realm" on most servers, and on
-- WoW Forever from the full name with its surname ("Name Surname") while the party list
-- has "Name" - the first word is the name
local function short(name)
  if type(name) ~= "string" or (Q.Secret and Q.Secret(name)) then return nil end
  return name:match("^[^%s%-]+") or name
end
local function me() return UnitName and short(UnitName("player")) end
local function isMe(sender) return short(sender) == me() end

local function channel()
  if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
  if IsInRaid and IsInRaid() then return "RAID" end
  if IsInGroup and IsInGroup() then return "PARTY" end
end
local function amLeader() return UnitIsGroupLeader and UnitIsGroupLeader("player") or false end
-- the group leader's name (nil when you lead or aren't in a group)
local function leaderName()
  if not (IsInGroup and IsInGroup()) or amLeader() then return nil end
  local raid = IsInRaid and IsInRaid()
  local n = raid and (GetNumGroupMembers and GetNumGroupMembers() or 0) or 4
  for i = 1, n do
    local u = (raid and "raid" or "party") .. i
    if UnitExists and UnitExists(u) and UnitIsGroupLeader(u) then return short(UnitName(u)) end
  end
end
S.LeaderName = leaderName
-- is someone (by name as short() gives it) in your group?
function S.InGroup(name)
  local raid = IsInRaid and IsInRaid()
  local n = raid and (GetNumGroupMembers and GetNumGroupMembers() or 0) or 4
  for i = 1, n do
    local u = (raid and "raid" or "party") .. i
    if UnitExists and UnitExists(u) and short(UnitName(u)) == name then return true end
  end
  return false
end

local function canSend()
  if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false end
  if C_ChatInfo.InChatMessagingLockdown then
    local ok, locked = pcall(C_ChatInfo.InChatMessagingLockdown)
    if ok and locked then return false end
  end
  return channel() ~= nil
end
-- /qc sync debug: every party-route message in chat (developer aid; not translated)
local function dbg(...)
  if not S.debug then return end
  local f = DEFAULT_CHAT_FRAME
  if f and f.AddMessage then f:AddMessage("|cff66ccff[Questicus party]|r " .. table.concat({ ... }, " ")) end
end
S.Dbg = dbg
local function brief(text) return #text > 60 and (text:sub(1, 60) .. "... (" .. #text .. ")") or text end

local function send(text)
  if not canSend() then dbg("can't send now:", brief(text)); return false end
  local ok, res = pcall(C_ChatInfo.SendAddonMessage, PREFIX, text, channel())
  dbg("sent", brief(text), "to", tostring(channel()), ok and ("result " .. tostring(res)) or ("error " .. tostring(res)))
  return true
end
S.Send = send

-- ------------------------------------------------------------------ the leader's side
-- followers: name -> true (they asked for the route)
S.followers = {}
local lastRoute, routeVer = nil, 0
-- the route as quest keys in order: a123 (pick up), c123 (do), t123 (hand in), b<item> (buy). Objective
-- steps carry where they are, "c123@<instance>:<x>:<y>" (world yards): a follower who can't do that quest
-- still goes there with you ("Help <leader>: ...")
function S.RouteKeys(steps)
  local out, seen = {}, {}
  for _, s in ipairs(steps or {}) do
    local letter = (s.type == "accept" and "a") or (s.type == "complete" and "c") or (s.type == "turnin" and "t") or nil
    if letter then
      local at = ""
      local p = s.point
      if p and p.i and p.x and p.y then at = ("@%d:%d:%d"):format(p.i, math.floor(p.x + 0.5), math.floor(p.y + 0.5)) end
      for _, id in ipairs(s.quests or {}) do
        local k = letter .. id
        if not seen[k] then seen[k] = true; out[#out + 1] = k .. at end
      end
    elseif s.type == "buy" and s.item then
      local k = "b" .. s.item
      if not seen[k] then seen[k] = true; out[#out + 1] = k end
    end
    if #out >= MAX_KEYS then break end
  end
  return table.concat(out, ",")
end
-- "R:<version>:<part>/<parts>:<keys>" - one route in as many messages as it takes
function S.SendRoute(force)
  if not amLeader() or not next(S.followers) then return end
  local route = S.RouteKeys(P.steps)
  if route == lastRoute and not force then return end
  lastRoute = route
  routeVer = (routeVer % 999) + 1
  local parts = {}
  local i = 1
  while i <= #route do
    -- cut after a comma so a key isn't split
    local j = math.min(#route, i + CHUNK - 1)
    if j < #route then
      local c = route:sub(i, j):match(".*(),")
      if c then j = i + c - 1 end
    end
    parts[#parts + 1] = route:sub(i, j)
    i = j + 1
  end
  if #parts == 0 then parts[1] = "" end
  for n, part in ipairs(parts) do send(("R:%d:%d/%d:%s"):format(routeVer, n, #parts, part)) end
end
Q:On("QC_PLAN_UPDATED", function()
  if amLeader() and next(S.followers) then Q.Throttle("partyroute", 2, function() S.SendRoute() end) end
end)

-- ------------------------------------------------------------------ the follower's side
local incoming = {}            -- version -> { parts }
local function stopSync(quiet)
  local was = P.sync
  P.sync = nil
  if was then
    if not quiet then Q:Print(L("You no longer follow %s's route.", was.leader or "?")) end
    send("U")
    P:Replan(0.2)
  end
  if Q.Guide and Q.Guide.Refresh then pcall(Q.Guide.Refresh, Q.Guide) end
end
S.Stop = stopSync

local function applyRoute(leader, route)
  local order, quests, list = {}, {}, {}
  local n = 0
  for k in route:gmatch("[^,]+") do
    local letter, rest = k:sub(1, 1), k:sub(2)
    local idS, pi, px, py = rest:match("^(%d+)@(%-?%d+):(%-?%d+):(%-?%d+)$")
    local id = tonumber(idS or rest)
    if id then
      n = n + 1
      local t = (letter == "a" and "accept") or (letter == "c" and "complete") or (letter == "t" and "turnin") or (letter == "b" and "buy")
      if t then
        local key = t .. ":" .. id
        if not order[key] then order[key] = n end
        if t ~= "buy" then quests[id] = true end
        list[#list + 1] = { t = t, id = id, n = n,
          p = pi and { i = tonumber(pi), x = tonumber(px), y = tonumber(py) } or nil }
      end
    end
  end
  -- the same quest under another id: one of a pair you can only ever take one of (Sister Pamela /
  -- Little Pamela - two givers, one hand-in). The leader has one, you the other: yours takes the
  -- leader's place in the order
  local alias = {}
  for id in pairs(quests) do
    if not QS.log[id] and not QS:Available(id) then
      local x = D:QuestExtra(id)
      local info = QS:Info(id)
      for _, ex in ipairs(x and x[5] or {}) do
        local exi = QS:Info(ex)
        local same = exi and info and exi.enders and info.enders and exi.enders[1] == info.enders[1]
        if same and not quests[ex] and (QS.log[ex] or QS:Available(ex)) then
          alias[id] = ex
          for _, t in ipairs({ "accept", "complete", "turnin" }) do
            local k = order[t .. ":" .. id]
            if k and not order[t .. ":" .. ex] then order[t .. ":" .. ex] = k end
          end
          break
        end
      end
    end
  end
  for id, ex in pairs(alias) do quests[ex] = true end
  P.sync = { leader = leader, order = order, quests = quests, list = list, alias = alias, at = now() }
  local can, have, total = 0, 0, 0
  for id in pairs(quests) do
    total = total + 1
    if QS.log[id] then have = have + 1 elseif QS:Available(id) then can = can + 1 end
  end
  P.sync.total, P.sync.have, P.sync.can = total, have, can
  dbg(("route from %s: %d steps, %d quests - %d in your log, %d you can pick up, %d not for you yet"):format(
    leader, n, total, have, can, total - have - can))
  P:Replan(0.2)
end

local function follow(leader)
  if not leader then return end
  P.sync = { leader = leader }            -- (no order yet: your own route until the leader's arrives)
  send("S")
  Q:Print(L("Following %s's route. /qc sync to stop.", leader))
  -- nothing back from the leader: its Questicus can't share a route (an older version) or it has none
  Q.After(12, function()
    if P.sync and P.sync.leader == leader and not P.sync.order then
      local v = S.versions[leader]
      if v then Q:Print(L("%s runs Questicus %s, which can't share its route - they need to update Questicus.", leader, v))
      else Q:Print(L("No route from %s yet - they need the newest Questicus for this.", leader)) end
    end
  end)
end
S.Follow = follow

-- the question: "follow <leader>'s route?"
local card
local function ask(leader)
  local T = Q.T
  if not card then
    card = T.Window("QuesticusPartySync", 320, 132, "Party route", nil)
    card:SetFrameStrata("DIALOG")
    card.text = T.Text(card, 12, T.c.text)
    card.text:SetPoint("TOPLEFT", 14, -32)
    card.text:SetPoint("RIGHT", -14, 0)
    card.text:SetJustifyH("LEFT")
    card.go = T.Button(card, L["Follow"], 96, 22)
    card.go:SetPoint("BOTTOMLEFT", 14, 12)
    card.go:SetScript("OnClick", function() card:Hide(); follow(card.leader) end)
    card.no = T.Button(card, L["Not now"], 90, 22)
    card.no:SetPoint("LEFT", card.go, "RIGHT", 8, 0)
    card.no:SetScript("OnClick", function() card:Hide() end)
  end
  card.leader = leader
  card.text:SetText(Q.Color("ffd24d", L("%s leads your group and uses Questicus.", leader)) .. "\n" ..
    Q.Color("c0c0c0", L["Follow the leader's route? You'll do the leader's quests in the same order, whatever your level or settings."]))
  card:ClearAllPoints()
  card:SetPoint("CENTER", 0, 160)
  card:Show()
end
S.Ask = ask

local asked = {}                -- leader -> true (asked once per group)
S.versions = {}                 -- name -> Questicus version it announced (News.lua)
S.hinted = {}                   -- name -> true: told you why there was no question
S.heardL = {}                   -- name -> true: said it leads with a Questicus that shares routes
Q:On("CHAT_MSG_ADDON", function(prefix, text, ch, sender)
  if prefix ~= "Questicus" or type(text) ~= "string" or Q.Secret(text) then return end
  local v = text:match("^V:(%d+%.%d+%.?%d*)$")
  if v and sender then S.versions[short(sender)] = v end
end)
local GROUP_CH = { PARTY = true, RAID = true, INSTANCE_CHAT = true }
function S.OnMessage(prefix, text, ch, sender)
  if prefix ~= PREFIX then return end
  -- (only your group's channels - a whisper from someone outside the group with the leader's first name was
  -- taken as the route - and never a secret sender / text: checked before anything uses them, the debug too)
  if not GROUP_CH[ch] then return end
  if type(sender) ~= "string" or (Q.Secret and (Q.Secret(sender) or Q.Secret(text))) then return end
  if S.debug then dbg("got", type(text) == "string" and brief(text) or tostring(text), "from", tostring(sender), "on", tostring(ch),
    (Q.Secret and (Q.Secret(text) or Q.Secret(sender))) and "(secret)" or "") end
  if type(text) ~= "string" or isMe(sender) then return end
  if Q.Secret and Q.Secret(text) then return end
  local who = short(sender)
  if text == "H" then
    -- someone joined and looks for a leader with Questicus
    if amLeader() then send("L") end
  elseif text == "L" then
    S.heardL[who] = true
    if who == leaderName() and askOn() and not (P.sync and P.sync.leader == who) and not asked[who] then
      asked[who] = true
      ask(who)
    end
  elseif text == "S" then
    if amLeader() then S.followers[who] = true; Q.After(0.5, function() S.SendRoute(true) end) end
  elseif text == "U" then
    S.followers[who] = nil
    if S.extras[who] then S.extras[who] = nil; P:Replan(0.5) end
  elseif text:sub(1, 2) == "X:" then
    -- a follower's own quests right by your route: a "Wait for <follower>" step there
    if not S.followers[who] then return end
    local list = {}
    for k in text:sub(3):gmatch("[^,]+") do
      local id, pi, px, py = k:match("^%a(%d+)@(%-?%d+):(%-?%d+):(%-?%d+)$")
      id = tonumber(id)
      if id and not list[id] then list[id] = { i = tonumber(pi), x = tonumber(px), y = tonumber(py) } end
    end
    if not next(list) then list = nil end
    S.extras[who] = list
    P:Replan(0.5)
  else
    local v, n, total, part = text:match("^R:(%d+):(%d+)/(%d+):(.*)$")
    if not v or not (P.sync and P.sync.leader == who) then return end
    v, n, total = tonumber(v), tonumber(n), tonumber(total)
    local buf = incoming[v] or { parts = {}, got = 0 }
    incoming[v] = buf
    if not buf.parts[n] then buf.parts[n] = part; buf.got = buf.got + 1 end
    if buf.got >= total then
      incoming = {}
      applyRoute(who, table.concat(buf.parts, "", 1, total))
    end
  end
end

-- following: tell the leader where your own quests by its route are (the first step of each, with the
-- spot), so the leader's route waits for you there; sent when it changes
S.extras = {}                  -- (leader's side) follower -> { [quest id] = point }
local lastExtras
function S.ExtraKeys(steps)
  local sync = P.sync
  if not (sync and sync.quests) then return "" end
  local out, seen = {}, {}
  for _, s in ipairs(steps or {}) do
    local letter = (s.type == "accept" and "a") or (s.type == "complete" and "c") or (s.type == "turnin" and "t") or nil
    local p = s.point
    if letter and p and p.i and p.x and p.y then
      for _, id in ipairs(s.quests or {}) do
        if not sync.quests[id] and not seen[id] and P.SyncSlot(p) then
          seen[id] = true
          out[#out + 1] = ("%s%d@%d:%d:%d"):format(letter, id, p.i, math.floor(p.x + 0.5), math.floor(p.y + 0.5))
        end
      end
    end
    if #out >= 8 then break end
  end
  return table.concat(out, ",")
end
Q:On("QC_PLAN_UPDATED", function()
  if not (P.sync and P.sync.order) then lastExtras = nil; return end
  Q.Throttle("partyextras", 2, function()
    if not (P.sync and P.sync.order) then return end
    local keys = S.ExtraKeys(P.steps)
    if keys ~= lastExtras then lastExtras = keys; send("X:" .. keys) end
  end)
end)

-- (leader) a follower's quest by your route: "Help <follower>: <quest>" as soon as your route gets there
local waitTasks = {}
P.AddPins(function(st)
  local out = {}
  for who, list in pairs(S.extras) do
    if S.followers[who] then
      for id, p in pairs(list) do
        local key = "wait:" .. who .. ":" .. id
        local task = waitTasks[key]
        if not task then
          local q = D:Quest(id)
          local title = (QS:Info(id) or {}).title or (q and q[1]) or ("#" .. id)
          task = { key = key, tex = "Interface\\Icons\\Ability_Warrior_BattleShout", title = title }
          waitTasks[key] = task
        end
        -- "Help <name>: Mrs. Dalson's Diary (completed)" - you did it already, they still need it
        local tag = QS:IsDone(id) and (" |cff7fdc5a(" .. L["completed"] .. ")|r") or ""
        task.text = L("Help %s: %s", who, "|cffffd100" .. task.title .. "|r") .. tag
        task.short = L("Help %s: %s", who, task.title) .. tag
        task.why = { QS:IsDone(id) and L["You've completed this quest - your party member still needs it and it's right by your route, so help them with it."]
          or L["Your party member follows your route - this quest of theirs is right here, so wait for them while they do it."] }
        out[#out + 1] = { task = task, point = p, t = 30 }
      end
    end
  end
  return out
end)

-- the leader's objective steps you can't do yourself (a quest you already did, or can't take yet): a
-- "Help <leader>" step at that spot, in the leader's order - so you stay together. It goes away when the
-- leader's route moves on (the leader's next route no longer has it).
local helpTasks = {}
P.AddTasks(function(st, lv, add, travel)
  local sync = P.sync
  if not (sync and sync.list and st.pos) then return end
  -- one step per quest of the leader's you can't do: at its objectives, or - for a quest that is only
  -- picked up and handed in (Mrs. Dalson's Diary, a talk-to quest) - where the leader picks it up / hands it in
  local pick = {}
  for _, e in ipairs(sync.list) do
    if e.p and e.t ~= "buy" then
      local cur = pick[e.id]
      if not cur or (e.t == "complete" and cur.t ~= "complete") then pick[e.id] = e end
    end
  end
  for _, e in ipairs(sync.list) do
    if pick[e.id] == e and not (sync.alias and sync.alias[e.id]) and not st.log[e.id] and not QS:Available(e.id, st) then
      local task = helpTasks[e.id]
      if not task then
        local q = D:Quest(e.id)
        local title = (QS:Info(e.id) or {}).title or (q and q[1]) or ("#" .. e.id)
        task = { key = "help:" .. e.id, tex = "Interface\\Icons\\Ability_Warrior_BattleShout", title = title }
        helpTasks[e.id] = task
      end
      task.sync = e.t .. ":" .. e.id
      local tag = QS:IsDone(e.id) and (" |cff7fdc5a(" .. L["completed"] .. ")|r") or ""
      task.text = L("Help %s: %s", sync.leader or "?", "|cffffd100" .. task.title .. "|r") .. tag
      task.short = L("Help %s: %s", sync.leader or "?", task.title) .. tag
      task.why = { L["On your party leader's route - you can't do this quest yourself, so you go along and help."] }
      local t = travel(st.pos, e.p, lv) + (e.t == "complete" and 90 or 20)
      add(task, e.p, t, QS.QuestXP(lv, lv))
    end
  end
end)

-- joining a group / the lead changing hands: look for a leader with Questicus
local wasIn, lastLeader = false, nil
local function rosterChanged()
  local inGroup = IsInGroup and IsInGroup() or false
  if not inGroup then
    if P.sync then stopSync() end
    S.followers, asked, S.lastCount = {}, {}, nil
    wasIn, lastLeader = false, nil
    return
  end
  local leader = leaderName()
  -- the one you followed isn't leading any more
  if P.sync and P.sync.leader ~= leader then stopSync() end
  if amLeader() then
    -- (someone joined, or the lead came to you: say you lead with Questicus - a joiner's own "H" can
    -- go out before its Questicus or yours was ready)
    local n = GetNumGroupMembers and GetNumGroupMembers() or 0
    if n ~= S.lastCount or lastLeader ~= false then
      Q.After(3, function() if amLeader() then send("L") end end)
    end
    S.lastCount = n
    -- followers who left the group
    for name in pairs(S.followers) do
      if not S.InGroup(name) then S.followers[name] = nil end
    end
  end
  if leader and (not wasIn or leader ~= lastLeader) and askOn() then
    Q.After(2, function() if leaderName() == leader then send("H") end end)
    -- no answer: say why there's no question, once per leader (a leader with an older Questicus
    -- announces its version; one without Questicus says nothing at all)
    Q.After(16, function()
      if leaderName() ~= leader or S.heardL[leader] or asked[leader] or (P.sync and P.sync.leader == leader) then return end
      if S.hinted[leader] then return end
      S.hinted[leader] = true
      local v = S.versions[leader]
      if v then Q:Print(L("%s runs Questicus %s, which can't share its route - they need to update Questicus.", leader, v))
      else Q:Print(L("No route from %s yet - they need the newest Questicus for this.", leader)) end
    end)
  end
  wasIn, lastLeader = true, leader or false
end
local function roster()
  local ok, err = pcall(rosterChanged)
  if not ok then dbg("error:", tostring(err)) end
end
Q:On("GROUP_ROSTER_UPDATE", function() Q.Throttle("partysync", 1, roster) end)
Q:On("PARTY_LEADER_CHANGED", function() Q.Throttle("partysync", 1, roster) end)
Q:On("QC_READY", function() Q.After(5, roster) end)

-- following: ask for the route again now and then (the leader may have reloaded and forgotten you)
local tick = CreateFrame("Frame")
local acc = 0
tick:SetScript("OnUpdate", function(_, el)
  acc = acc + el
  if acc < 60 then return end
  acc = 0
  if P.sync and P.sync.leader == leaderName() then
    send("S")
    -- and your own quests by the route again (the leader may have reloaded and lost them)
    if lastExtras and lastExtras ~= "" then Q.After(1, function() send("X:" .. lastExtras) end) end
  end
end)

if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX) end
Q:On("CHAT_MSG_ADDON", function(prefix, text, ch, sender)
  local ok, err = pcall(S.OnMessage, prefix, text, ch, sender)
  if not ok then dbg("error:", tostring(err)); error(err) end
end)

-- /qc sync status: who leads, whether their Questicus shares routes, the versions heard
local function status()
  if not (IsInGroup and IsInGroup()) then Q:Print(L["Party route: you're not in a group."]); return end
  if amLeader() then
    local v = {}
    for name, ver in pairs(S.versions) do v[#v + 1] = name .. " " .. ver end
    table.sort(v)
    Q:Print(L("Party route: you lead your group. Questicus heard from: %s.", #v > 0 and table.concat(v, ", ") or "-"))
    send("L")
    for who in pairs(S.followers) do
      local ids = {}
      for id in pairs(S.extras[who] or {}) do ids[#ids + 1] = tostring(id) end
      dbg(("follower %s; their own quests by your route: %s"):format(who, #ids > 0 and table.concat(ids, " ") or "none"))
    end
    return
  end
  if P.sync and P.sync.order then dbg("your own quests by the leader's route: " .. ((lastExtras and lastExtras ~= "") and lastExtras or "none")) end
  local leader = leaderName() or "?"
  local ver = S.versions[leader] or "?"
  if P.sync and P.sync.leader == leader and P.sync.total then
    Q:Print(L("Following %s's route: %d of the leader's %d quests are in your log or yours to pick up.", leader,
      (P.sync.have or 0) + (P.sync.can or 0), P.sync.total))
  end
  if S.heardL[leader] then
    Q:Print(L("Party route: %s leads your group and shares routes (Questicus %s).", leader, ver))
  else
    Q:Print(L("Party route: %s leads your group, but their Questicus hasn't answered (Questicus %s) - they need the newest Questicus.", leader, ver))
  end
  send("H")
  if Q.News and Q.News.Broadcast then pcall(Q.News.Broadcast) end
end
S.Status = status

Q:Command("sync", "follow the party leader's route / stop following it (status: what it sees)", function(arg)
  if type(arg) == "string" and arg:lower():find("status") then status(); return end
  if type(arg) == "string" and arg:lower():find("debug") then
    S.debug = not S.debug
    Q:Print(S.debug and L["Party route messages are shown in chat."] or L["Party route messages are no longer shown."])
    if S.debug then status() end
    return
  end
  if P.sync then stopSync(); return end
  local leader = leaderName()
  if not leader then Q:Print(L["You need to be in a group someone else leads."]); return end
  follow(leader)
end)
