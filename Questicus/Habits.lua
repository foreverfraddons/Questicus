-- It notices how you play (design board 9, approved by the user 2026-12-26: "I also like the choose as you go method for mode"): the same thing three
-- times on one day, and Questicus asks once whether the mode should follow. Nothing ever changes by itself. What it asks and what each answer
-- does: Setup.lua (group "How you play"); the card and when it keeps quiet: Ask.lua. This file only counts.
local Q = Questicus
local D, P, QS = Q.Data, Q.Planner, Q.Quests
local MO, SU, A, GR = Q.Modes, Q.Setup, Q.Ask, Q.Grind
local HA = {}
Q.Habits = HA
HA.TIMES = 3
HA.CAMP, HA.FIGHTS, HA.NEAR = 600, 12, 150          -- seconds, fights and yards that make a camp

-- Q.char.habit = { day, n = { [what] = { [key] = true } } }: only today counts
local function today() return date and date("%Y-%m-%d") or "" end
local function store()
  local h = Q.char.habit
  if type(h) ~= "table" or type(h.n) ~= "table" or h.day ~= today() then h = { day = today(), n = {} }; Q.char.habit = h end
  return h.n
end
-- one more of it (key: the same thing twice counts once). Asks at the third
function HA.Count(what, key)
  if not A.Open(what) then return false end
  local n = store()
  local t = type(n[what]) == "table" and n[what] or {}
  n[what] = t
  t[tostring(key)] = true
  local c = 0
  for _ in pairs(t) do c = c + 1 end
  if c < HA.TIMES then return false end
  -- (put off: counted from the start again)
  n[what] = nil
  A.Moment(what)
  return true
end
-- your own mode decides: not while something runs on top of it, nor with only your own quests
local function normal() return Q.char ~= nil and Q.char.surveyDone and Q.prefs ~= nil and MO.Now() == nil and not P.Unguided() and not P.Idle() end
local function style() return MO.Get(MO.Cur(), "style") end

-- a step skipped by hand (Guide.lua, GD.SkipStep; before it is gone)
function HA.Skipped(s)
  if not s or not normal() then return end
  if s.item then
    local r = D:Item(s.item)
    if r and (r[5] == 2 or r[5] == 4) and SU.Read("P", "gear") == "route" then HA.Count("h_gear", s.item) end
    return
  end
  local id = s.quests and s.quests[1]
  if not id then return end
  if s.type == "accept" then HA.Count("h_own", id)
  elseif s.type ~= "turnin" and style() ~= "speed" then HA.Count("h_skip", id) end
end
local function grouped() return IsInGroup and IsInGroup() and not (IsInRaid and IsInRaid()) or false end
-- a quest taken that the route didn't ask for
local function onRoute(id)
  if Q.char.forced and Q.char.forced[id] or P.focusSet and P.focusSet[id] or P.goalSet and P.goalSet[id] then return true end
  for _, s in ipairs(P.steps or {}) do for _, q in ipairs(s.quests or {}) do if q == id then return true end end end
  return false
end
-- (what an NPC offers right after a hand-in, what a friend shares and what Questicus takes itself isn't your own choice)
local handed = -100
Q:On("QUEST_ACCEPTED", function(a, b)
  -- (the quest's id is the only or the second thing said, by client)
  local id = type(b) == "number" and b or a
  if not A.Open("h_extra") or type(id) ~= "number" or Q.Secret(id) or not normal() or style() == "complete" then return end
  if (GetTime and GetTime() or 0) - handed < 6 or grouped() or Q.Books and Q.Books.Handles(id) or Q.Secrets and Q.Secrets.HiddenGiver and Q.Secrets.HiddenGiver(id) then return end
  if #(P.steps or {}) > 0 and not onRoute(id) then HA.Count("h_extra", id) end
end)
-- a group quest done together
HA.Together = grouped
Q:On("QUEST_TURNED_IN", function(id)
  handed = GetTime and GetTime() or 0
  if not A.Open("h_group") or type(id) ~= "number" or Q.Secret(id) or not grouped() or not normal() or SU.Read("P", "elite") == "group" then return end
  local i = QS:Info(id)
  if i and i.elite then HA.Count("h_group", id) end
end)

-- ------------------------------------------------------------------ "Yes, in this party": back as it was when the party ends
-- Q.char.groupNow = { mode, was }
function HA.PartyOn()
  local m = MO.Cur()
  -- (said before in another mode: that one is as it was)
  local g = Q.char.groupNow
  if type(g) == "table" and g.mode ~= m then if MO.Known(g.mode) and MO.Get(g.mode, "elite") == "group" then MO.Set(g.mode, "elite", g.was) end; Q.char.groupNow = nil end
  if not Q.char.groupNow then Q.char.groupNow = { mode = m, was = MO.Get(m, "elite") } end
  MO.Set(m, "elite", "group")
end
function HA.PartyOver()
  local g = Q.char and Q.char.groupNow
  if type(g) ~= "table" or grouped() or IsInRaid and IsInRaid() then return end
  Q.char.groupNow = nil
  -- (it was for that party: the next one may ask again)
  SU.Cfg().ans.h_group = nil
  -- (changed by hand meanwhile: that stays)
  if MO.Known(g.mode) and MO.Get(g.mode, "elite") == "group" then MO.Set(g.mode, "elite", g.was); Q:Print(Q.L["The party is over: group quests are off your route again."]) end
end
-- (a loading screen says "no group" for a moment)
local function soon() Q.Throttle("partyover", 6, HA.PartyOver) end
Q:On("GROUP_ROSTER_UPDATE", function() if Q.char and Q.char.groupNow then soon() end end)
Q:On("PLAYER_ENTERING_WORLD", function() if Q.char and Q.char.groupNow then soon() end end)

-- ------------------------------------------------------------------ killing in one place, no quest moving on
local camp
Q:On("QC_QUESTS_CHANGED", function() camp = nil end)
Q:On("PLAYER_REGEN_ENABLED", function()
  if not A.Open("h_camp") or not normal() or IsInInstance and IsInInstance() then camp = nil return end
  local me, t = D:PlayerPos(), GetTime and GetTime() or 0
  if not me then return end
  if not camp or camp.i ~= me.i or (camp.x - me.x) ^ 2 + (camp.y - me.y) ^ 2 > HA.NEAR ^ 2 then camp = { i = me.i, x = me.x, y = me.y, t = t, n = 1 } return end
  camp.n = camp.n + 1
  if camp.n < HA.FIGHTS or t - camp.t < HA.CAMP then return end
  -- (it says it knows a better place: only when it does)
  -- (two seconds later you may be fighting again: then after the next one)
  if HA.Better(me) then Q.After(2, function() if camp and A.Fits("h_camp") and not A.Busy() then A.Moment("h_camp"); if A.card and A.card:IsShown() and A.card.key == "h_camp" then camp = nil end end end) else GR.Fresh() end
end)
-- the best place that isn't this one
function HA.Better(me)
  me = me or D:PlayerPos()
  for _, s in ipairs(GR.list or {}) do
    if not me or s.i ~= me.i or (s.x - me.x) ^ 2 + (s.y - me.y) ^ 2 > 300 ^ 2 then return s end
  end
end
