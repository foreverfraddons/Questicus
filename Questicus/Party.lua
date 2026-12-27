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
S.Short, S.Channel = short, channel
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
-- the route with a dungeon run step's hand-ins / pick-ups inside put back as the steps they are, before or
-- after it (what goes to the party is step by step)
function S.Flat(steps)
  local flat = {}
  for _, s in ipairs(steps or {}) do
    if s.inside then
      for _, part in ipairs(s.inside) do if part.before then flat[#flat + 1] = part.step end end
      flat[#flat + 1] = s
      for _, part in ipairs(s.inside) do if not part.before then flat[#flat + 1] = part.step end end
    else
      flat[#flat + 1] = s
    end
  end
  return flat
end
function S.RouteKeys(steps)
  local out, seen = {}, {}
  for _, s in ipairs(S.Flat(steps)) do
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
  -- (your route paused: the party keeps the route it had - a pause isn't an empty route for everyone)
  local route
  if P.Idle() or (Q.RunGuide and Q.RunGuide.On()) or (Q.Grind and Q.Grind.On()) or (Q.Farm and Q.Farm.On()) then   -- (grind mode: the same, its stops aren't quests)
    if not (force and lastRoute) then return end
    route = lastRoute
  else
    route = S.RouteKeys(P.steps)
  end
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
local incoming = {}            -- (of the leader you follow) version -> { parts }
local function stopSync(quiet)
  local was = P.sync
  P.sync, incoming = nil, {}
  if S.ForgetAsks then S.ForgetAsks() end
  if was then
    if not quiet then Q:Print(L("You no longer follow %s's route.", was.leader or "?")) end
    send("U")
    P:Replan(0.2)
  end
  if Q.Guide and Q.Guide.Refresh then pcall(Q.Guide.Refresh, Q.Guide) end
end
S.Stop = stopSync

local function applyRoute(leader, route)
  -- (the same as before - the leader says it again for whoever asked: nothing to plan anew)
  local mine = 0
  for _ in pairs(QS.done or {}) do mine = mine + 1 end
  mine = mine .. ":" .. (QS.logCount or 0) .. ":" .. (Q.player.level or 0)      -- (what is yours to do may have changed since)
  if P.sync and P.sync.leader == leader and P.sync.route == route and P.sync.mine == mine and not Q.char.paused then return end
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
  -- (a focus the same leader accepted for you to do while they help: kept with the new route)
  local old = P.sync
  local keep = old and old.leader == leader
  -- (a paused route: once the leader's route is here you follow it - no pause left over for later)
  if Q.char.paused then
    Q.char.paused = nil
    Q:Print(L["Your route isn't paused any more - you follow the leader's route now."])
    Q:Send("QC_PREFS_CHANGED")
  end
  P.sync = { leader = leader, route = route, mine = mine, order = order, quests = quests, list = list, alias = alias, at = now(),
    focus = keep and old.focus or nil, focusHad = keep and old.focusHad or nil, focusAt = keep and old.focusAt or nil }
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
  -- (the question can stand there longer than the group)
  if not leader or leader ~= leaderName() then return end
  incoming = {}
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
    if amLeader() then S.followers[who] = true; Q.Throttle("partyroutesend", 2, function() S.SendRoute(true) end) end
  elseif text == "U" then
    S.followers[who] = nil
    if S.extras[who] then S.extras[who] = nil; P:Replan(0.5) end
    if S.helpFocus and S.helpFocus.who == who then S.EndHelp(false) end
  elseif text == "J" or text:sub(1, 2) == "I:" then
    -- what somebody has of the things a dungeon's bosses need (Run.lua)
    if Q.RunGuide then Q.RunGuide.OnParty(who, text) end
  elseif text:sub(1, 1) == "F" and text:match("^F%u?:%d") then
    S.OnFocusMessage(who, text)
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
    if total < 1 or total > 40 or n < 1 or n > total then return end
    local buf = incoming[v]
    -- (another route under the same number: the leader reloaded)
    if not buf or buf.total ~= total or buf.parts[n] and buf.parts[n] ~= part then buf = { parts = {}, got = 0, total = total } end
    incoming[v] = buf
    if not buf.parts[n] then buf.parts[n] = part; buf.got = buf.got + 1 end
    if buf.got >= total then
      incoming = {}
      local route = table.concat(buf.parts, "", 1, total)
      -- (an empty one: the leader has none right now - what you have stays)
      if route ~= "" or not P.sync.order then applyRoute(who, route) end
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
  for _, s in ipairs(S.Flat(steps)) do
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
    -- (one you do yourself earlier in this very route is no reason to help)
    local mine = st.done and st.done[e.id] and not QS:IsDone(e.id)
    if pick[e.id] == e and not mine and not (sync.alias and sync.alias[e.id]) and not st.log[e.id] and not QS:Available(e.id, st) then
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

-- ------------------------------------------------------------------ asking the leader for a focus
-- Following a route, your own focus can't go before the leader's order. So a focus (tracker Ctrl-click or
-- menu, the guide's "Ask the leader to focus this") asks the leader instead - a quest on the leader's route
-- or one of your own. The leader gets a card: Focus puts it first in the leader's route (and so in yours,
-- and EverArrow follows it on both sides). A quest the leader can't do (done already, can't take it)
-- gives the leader a "Help <you>" step first and puts your own steps for it before the leader's order
-- (P.sync.focus).
-- Messages (the group hears them all, so answers name the member they are for):
--   F:<id>[@i:x:y]          member -> leader: please focus this (where it is on your route)
--   FA:<id>:<h or ->:<who>  leader: accepted (h = the leader helps, you do it first)
--   FN:<id>:<who>           leader: not now
--   FC:<id>:<who>           leader: your help focus is over (the leader's own pick, or the leader lost it)
--   FE:<id>                 member: my help focus is over (handed in, abandoned, stopped)
--   FP:<id>@i:x:y           member: where my help focus is now (also every minute)
local REQ_AGE = 300              -- a request older than this (seconds) is dropped unanswered
local function title(id)
  local i = QS:Info(id)
  local q = D:Quest(id)
  return (i and i.title) or (QS.log[id] and QS.log[id].title) or (q and q[1]) or ("#" .. id)
end
local function pointKey(p)
  if not (p and p.i and p.x and p.y) then return "" end
  return ("@%d:%d:%d"):format(p.i, math.floor(p.x + 0.5), math.floor(p.y + 0.5))
end
local function readPoint(s)
  local pi, px, py = (s or ""):match("^@(%-?%d+):(%-?%d+):(%-?%d+)$")
  if pi then return { i = tonumber(pi), x = tonumber(px), y = tonumber(py) } end
end
-- the first step of yours for a quest (where it is) - for your help focus, the first step of it or the
-- earlier chain quests it needs (P.focusSet), which is where you go first
local function firstPoint(id)
  local set = (P.sync and P.sync.focus == id and P.focusSet) or { [id] = true }
  for _, s in ipairs(P.steps or {}) do
    for _, part in ipairs(s.inside or {}) do                -- (a dungeon run's hand-ins / pick-ups inside)
      for _, q in ipairs(part.step.quests or {}) do
        if set[q] and part.step.point and part.step.point.i then return part.step.point end
      end
    end
    for _, q in ipairs(s.quests or {}) do
      if set[q] and s.point and s.point.i then return s.point end
    end
  end
end

-- (member) following a leader whose route has arrived: a focus becomes a request
function S.Asks() return P.sync ~= nil and P.sync.order ~= nil and P.sync.leader ~= nil end
local pending = {}               -- quest id -> the ask (waiting for the leader's answer)
local lastFP
function S.RequestFocus(id)
  id = tonumber(id)
  if not (id and S.Asks()) then return false end
  local leader = P.sync.leader
  if not send("F:" .. id .. pointKey(firstPoint(id))) then
    Q:Print(L["Can't reach your group right now - try again in a moment."])
    return true
  end
  local ask = { at = now(), leader = leader }
  pending[id] = ask
  Q:Print(L("Asked %s to focus %s.", leader, title(id)))
  Q.After(30, function()
    if pending[id] == ask then
      pending[id] = nil
      if P.sync and P.sync.leader == leader then
        Q:Print(L("No answer from %s yet about %s - they may be busy, or need the newest Questicus.", leader, title(id)))
      end
    end
  end)
  return true
end
-- your help focus (the leader can't do it): what the tracker shows as focused while following
function S.SyncFocus() return P.sync and P.sync.focus or nil end
local function clearFocus()
  if P.sync then P.sync.focus, P.sync.focusHad = nil, nil end
  lastFP = nil
end
function S.EndFocus(quiet)
  local id = P.sync and P.sync.focus
  if not id then return end
  clearFocus()
  send("FE:" .. id)
  if not quiet then Q:Print(L["focus off - back to the normal route"]) end
  P:Replan(0.2)
end
-- (member) the help focus is over when it's handed in, leaves your log after being in it, or can't be
-- done at all (not in your log, nothing on your route for it)
local function checkFocusDone()
  local id = P.sync and P.sync.focus
  if not id then return end
  if QS.log[id] then P.sync.focusHad = true
  elseif QS:IsDone(id) or P.sync.focusHad then S.EndFocus(true) end
end
Q:On("QUEST_TURNED_IN", function(id) if P.sync and P.sync.focus == id then S.EndFocus(true) end end)
Q:On("QC_QUESTS_CHANGED", function() pcall(checkFocusDone) end)
-- (member) tell the leader where your help focus is now (its first step changed)
local function focusPoint()
  local id = P.sync and P.sync.focus
  if not id then return end
  local k = pointKey(firstPoint(id))
  if k == "" then
    -- (not right after the answer: the route with it may still be being worked out)
    if not QS.log[id] and now() - (P.sync.focusAt or 0) > 10 then
      Q:Print(L("You can't do %s right now - back to %s's route.", title(id), P.sync.leader or "?"))
      S.EndFocus(true)
    end
    return
  end
  if k ~= lastFP then lastFP = k; send("FP:" .. id .. k) end
end
S.FocusPoint = focusPoint
Q:On("QC_PLAN_UPDATED", function()
  if not (P.sync and P.sync.focus) then return end
  Q.Throttle("partyfocuspt", 2, focusPoint)
end)
-- (member, every minute with the route request) the leader may have reloaded: say it again; a leader
-- that no longer has it answers FC
function S.FocusTick()
  local id = P.sync and P.sync.focus
  if not id then return end
  local k = lastFP or pointKey(firstPoint(id))
  if k ~= "" then lastFP = k; send("FP:" .. id .. k) end
end

-- (leader) the requests waiting for an answer, one card at a time
S.requests = {}                  -- { { who, id, point, at } ... }
S.helpFocus = nil                -- { who, id, point }: a member's quest you can't do, helped first
local fcard
local function canDo(id)
  if QS.log[id] or QS:Available(id) then return true end
  if QS:IsDone(id) or not P.NeedChain then return false end
  for q in pairs(P.NeedChain(id)) do
    if QS.log[q] or QS:Available(q) then return true end
  end
  return false
end
S.CanDo = canDo
local function endHelp(tell)
  local h = S.helpFocus
  if not h then return end
  S.helpFocus = nil
  if tell then send("FC:" .. h.id .. ":" .. h.who) end
  P:Replan(0.2)
end
S.EndHelp = endHelp
local function fresh(r) return r and (now() - (r.at or 0)) <= REQ_AGE end
local showNext
function S.Answer(yes)
  local r = table.remove(S.requests, 1)
  if fcard then fcard:Hide() end
  if r and not fresh(r) then
    Q:Print(L("%s's request for %s is too old - they can ask again.", r.who, title(r.id)))
  elseif r and S.followers[r.who] then
    if not yes then
      send("FN:" .. r.id .. ":" .. r.who)
    elseif canDo(r.id) then
      -- (accepting while your route is paused: you lead again - the focus can't go first in a paused route)
      if P.Paused() then P.SetPaused(false) end
      if Q.Grind and Q.Grind.On() then Q.Grind.Stop() end
      endHelp(true)
      Q.char.focus = nil
      if Q.Tracker and Q.Tracker.Focus then Q.Tracker:Focus(r.id) else Q.char.focus = r.id; P:BuildAsync() end
      send("FA:" .. r.id .. ":-:" .. r.who)
      Q:Print(L("Focus for %s: %s - the route goes there first.", r.who, title(r.id)))
    else
      if P.Paused() then P.SetPaused(false) end
      if Q.Grind and Q.Grind.On() then Q.Grind.Stop() end
      endHelp(true)
      S.helpFocus = { who = r.who, id = r.id, point = r.point }
      send("FA:" .. r.id .. ":h:" .. r.who)
      Q:Print(L("You can't do %s yourself - your route helps %s with it first.", title(r.id), r.who))
      P:Replan(0.2)
    end
  end
  if #S.requests > 0 then Q.After(0.3, showNext) end
end
showNext = function()
  -- (members who stopped following, requests too old to answer)
  while S.requests[1] and not (S.followers[S.requests[1].who] and fresh(S.requests[1])) do table.remove(S.requests, 1) end
  local r = S.requests[1]
  if not r then if fcard then fcard:Hide() end return end
  local T = Q.T
  if not fcard then
    fcard = T.Window("QuesticusPartyFocus", 320, 140, "Party focus", nil)
    fcard:SetFrameStrata("DIALOG")
    fcard.text = T.Text(fcard, 12, T.c.text)
    fcard.text:SetPoint("TOPLEFT", 14, -32)
    fcard.text:SetPoint("RIGHT", -14, 0)
    fcard.text:SetJustifyH("LEFT")
    fcard.go = T.Button(fcard, L["Focus"], 96, 22)
    fcard.go:SetPoint("BOTTOMLEFT", 14, 12)
    fcard.go:SetScript("OnClick", function() S.Answer(true) end)
    fcard.no = T.Button(fcard, L["Not now"], 90, 22)
    fcard.no:SetPoint("LEFT", fcard.go, "RIGHT", 8, 0)
    fcard.no:SetScript("OnClick", function() S.Answer(false) end)
    -- (closing it is an answer too: the next one waits behind it)
    if fcard.close then fcard.close:SetScript("OnClick", function() S.Answer(false) end) end
  end
  local note = canDo(r.id) and L["Focus puts it first in your route - and in theirs."]
    or L("You can't do this quest yourself - Focus puts a \"Help %s\" step first in your route.", r.who)
  fcard.text:SetText(Q.Color("ffd24d", L("%s asks you to focus:", r.who)) .. "\n" .. Q.Color("ffffff", title(r.id)) ..
    "\n" .. Q.Color("c0c0c0", note))
  fcard:ClearAllPoints()
  -- (on your guide window when it's open, else in the middle)
  local g = _G.QuesticusGuide
  if g and g.IsShown and g:IsShown() then fcard:SetPoint("TOP", g, "BOTTOM", 0, -6)
  else fcard:SetPoint("CENTER", 0, 160) end
  fcard:Show()
end
S.ShowRequest = showNext
local function onFocusMessage(who, text)
  local kind, idS, rest = text:match("^(F%u?):(%d+)(.*)$")
  local id = tonumber(idS)
  if not (kind and id) then return false end
  if kind == "F" then
    -- (leader) a member following you asks
    if not (amLeader() and S.followers[who]) or not (QS:Info(id) or D:Quest(id)) then return true end
    for _, r in ipairs(S.requests) do if r.who == who and r.id == id then r.at = now(); return true end end
    if #S.requests >= 8 then return true end
    S.requests[#S.requests + 1] = { who = who, id = id, point = readPoint(rest), at = now() }
    if not (fcard and fcard:IsShown()) then showNext() end
  elseif kind == "FE" or kind == "FP" then
    if not amLeader() then return true end
    local h = S.helpFocus
    if not (h and h.who == who and h.id == id) then
      -- (a member still helped by a leader that no longer has it - after a /reload: end it on their side)
      if kind == "FP" and S.followers[who] then send("FC:" .. id .. ":" .. who) end
      return true
    end
    if kind == "FE" then endHelp(false); Q:Print(L("%s is done with %s - back to your route.", who, title(id)))
    else
      local p = readPoint(rest)
      if p and pointKey(p) ~= pointKey(h.point) then h.point = p; P:Replan(0.5) end
    end
  else
    -- (member) the answer from the leader you follow, for you
    if not (P.sync and P.sync.leader == who) then return true end
    local flag, to
    if kind == "FA" then flag, to = rest:match("^:([h%-]):(.+)$") else to = rest:match("^:(.+)$") end
    if short(to) ~= me() then return true end
    if kind == "FA" then
      pending[id] = nil
      if flag == "h" then
        P.sync.focus, P.sync.focusHad, P.sync.focusAt, lastFP = id, QS.log[id] ~= nil, now(), nil
        Q:Print(L("%s can't do %s - they come along and help: it goes first in your route.", who, title(id)))
        -- (nothing of it on your route by then: it can't be done now - focusPoint ends it)
        Q.After(11, function() if P.sync and P.sync.focus == id then pcall(focusPoint) end end)
      else
        if P.sync.focus then clearFocus() end
        Q:Print(L("%s accepted: %s goes first.", who, title(id)))
      end
      P:Replan(0.2)
    elseif kind == "FN" then
      pending[id] = nil
      Q:Print(L("%s didn't make %s the focus.", who, title(id)))
    elseif kind == "FC" then
      if P.sync.focus == id then
        clearFocus()
        Q:Print(L("%s ended the focus on %s.", who, title(id)))
        P:Replan(0.2)
      end
    end
  end
  return true
end
S.OnFocusMessage = onFocusMessage
-- (member) stopping following: nothing waits for the old leader's answer
S.ForgetAsks = function() wipe(pending); lastFP = nil end
-- (leader) the help focus: a "Help <member>" step first in your route, wherever it is
local helpTask
P.AddPins(function(st)
  local h = S.helpFocus
  if not (h and h.point and S.followers[h.who]) then return {} end
  if not helpTask or helpTask.id ~= h.id or helpTask.who ~= h.who then
    helpTask = { key = "helpfocus:" .. h.who .. ":" .. h.id, id = h.id, who = h.who,
      tex = "Interface\\Icons\\Ability_Warrior_BattleShout", title = title(h.id) }
  end
  local tag = QS:IsDone(h.id) and (" |cff7fdc5a(" .. L["completed"] .. ")|r") or ""
  helpTask.text = L("Help %s: %s", h.who, "|cffffd100" .. helpTask.title .. "|r") .. tag
  helpTask.short = L("Help %s: %s", h.who, helpTask.title) .. tag
  helpTask.why = { L["Your party member asked for this as the focus - you can't do it yourself, so you go along and help."] }
  return { { task = helpTask, point = h.point, t = 60, first = true } }
end)

-- joining a group / the lead changing hands: look for a leader with Questicus
local wasIn, lastLeader = false, nil
local function rosterChanged()
  local inGroup = IsInGroup and IsInGroup() or false
  if not inGroup then
    if P.sync then stopSync() end
    S.followers, asked, S.lastCount = {}, {}, nil
    wasIn, lastLeader = false, nil
    lastRoute = nil                   -- (a paused leader of the next group has no old route to send again)
    if S.helpFocus then S.helpFocus = nil; P:Replan(0.2) end
    wipe(S.requests)
    if fcard then fcard:Hide() end
    if card then card:Hide() end
    if next(S.extras) then S.extras = {}; P:Replan(0.2) end
    return
  end
  local leader = leaderName()
  if card and card:IsShown() and card.leader ~= leader then card:Hide() end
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
      if not S.InGroup(name) then
        S.followers[name] = nil
        if S.extras[name] then S.extras[name] = nil; P:Replan(0.2) end
      end
    end
    if S.helpFocus and not S.followers[S.helpFocus.who] then S.EndHelp(false) end
  elseif S.helpFocus or #S.requests > 0 then
    -- (the lead went to someone else)
    if S.helpFocus then S.helpFocus = nil; P:Replan(0.2) end
    wipe(S.requests)
    if fcard then fcard:Hide() end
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
local tick = Q.Worker()
local acc = 0
tick:SetScript("OnUpdate", function(_, el)
  acc = acc + el
  if acc < 60 then return end
  acc = 0
  if P.sync and P.sync.leader == leaderName() then
    send("S")
    if S.FocusTick then Q.After(2, S.FocusTick) end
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
