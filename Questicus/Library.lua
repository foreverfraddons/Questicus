-- The library run in Dire Maul (user 2026-12-24, Anthion's Old Friend: "it takes you to the library which is in north, and doing the library run is
-- possible solo (lookup ledge skip) ... it requires the key from dire maul east, guide the player to the key first if they don't have it, take start at
-- south entrance ... then after they have the key guide them to the north side for the library skip").
-- Outside: a hand-in or pick-up in the library leads to the north door; without the Crescent Key a step before it leads to Pusillin, in by the south
-- door of the east wing. Inside: only what the errand needs - Pusillin until you have the key; in the north the ledge past the ogres, then the
-- lorekeepers, no boss. The wing's bosses are one line of the Menu away.
-- "Make sure your not guiding some to get a key they already have": looked for on the keyring, in the bags and in the bank; seen once, it counts from then
-- on; while the game still loads your bags nothing is said about it.
local Q = Questicus
local L = Q.L
local T, D, QS, P = Q.T, Q.Data, Q.Quests, Q.Planner
local LB = {}
Q.Library = LB

LB.INST, LB.AREA, LB.KEY = 429, 2557, 18249
LB.PICK = 300                                     -- a rogue's lockpicking for these doors
LB.KEEPERS = { c16032 = true, c14368 = true, c14381 = true, c14382 = true, c14383 = true, c14371 = true }
-- the doors outside (the game's own area triggers) and the south door's spot inside
LB.SOUTH, LB.NORTH = { i = 1, x = -3981.6, y = 771.2, z = 161 }, { i = 1, x = -3520.6, y = 1068.7, z = 161.1 }
LB.OUT = { x = -201.11, y = -328.66 }
LB.LEDGE = { x = 333, y = 40 }                    -- under the wall left of the stairs
LB.TASK = "dm-key"

local function c(hex, s) return Q.Color(hex, s) end
local DIM, GOLD = T.HEX.dim, T.HEX.gold
local function keyName() return (Q.GetItemInfo(LB.KEY)) or D:Name("i" .. LB.KEY) end

-- ------------------------------------------------------------------ the key
local function count(...)
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  local ok, n = pcall(f or function() end, LB.KEY, ...)
  if not ok or Q.Secret(n) then return nil end    -- (the game doesn't say: not known)
  return tonumber(n) or 0
end
-- a rogue's lockpicking (QS.Skills has it only without a profession)
local function lockpicking()
  local n = (QS.Skills() or {})[633] or 0
  if not (GetNumSkillLines and GetSkillLineInfo) then return n end
  local name = C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillDisplayName and select(2, pcall(C_TradeSkillUI.GetTradeSkillDisplayName, 633)) or nil
  local ok, lines = pcall(GetNumSkillLines)
  for i = 1, ok and not Q.Secret(lines) and tonumber(lines) or 0 do
    local ok2, s, header, _, rank = pcall(GetSkillLineInfo, i)
    if ok2 and not Q.Secret(s) and not Q.Secret(rank) and not header and s and (s == "Lockpicking" or s == name) then n = math.max(n, tonumber(rank) or 0) end
  end
  return n
end
local function onKeyring()
  local C = C_Container
  if not (C and C.GetContainerNumSlots and C.GetContainerItemID) then return false end
  local bags = { rawget(_G, "KEYRING_CONTAINER") or -2 }
  local k = Enum and Enum.BagIndex and Enum.BagIndex.Keyring
  if k and k ~= bags[1] then bags[2] = k end
  for _, b in ipairs(bags) do
    local ok, n = pcall(C.GetContainerNumSlots, b)
    for s = 1, ok and not Q.Secret(n) and tonumber(n) or 0 do
      local ok2, id = pcall(C.GetContainerItemID, b, s)
      if ok2 and not Q.Secret(id) and id == LB.KEY then return true end
    end
  end
  return false
end
-- "have" (with you, or a rogue who can pick these locks), "bank", "no"; nil: not known (the bags aren't loaded yet)
function LB.Key()
  if not Q.char then return nil end
  local bags, all = count(), count(true)
  if (bags or 0) > 0 or onKeyring() then Q.char.dmKey = true; return "have" end
  if (all or 0) > 0 then return "bank" end
  if Q.char.dmKey then return "have" end
  if Q.player.class == "ROGUE" and lockpicking() >= LB.PICK then return "have" end
  if not (bags and all) then return nil end
  local C = C_Container
  if C and C.GetContainerNumSlots then
    local ok, n = pcall(C.GetContainerNumSlots, 0)
    if ok and not Q.Secret(n) and (tonumber(n) or 0) == 0 then return nil end
  end
  return "no"
end
-- "I have the key already" in the step's menu
function LB.SayHave() Q.char.dmKey = true; Q.Guide.focus = 1; P:Build(); Q.Guide:Refresh() end

-- ------------------------------------------------------------------ outside: the route
-- a quest's NPC stands in the library, nowhere else
local function only(keys)
  for _, k in ipairs(keys or {}) do if not LB.KEEPERS[k] then return false end end
  return keys ~= nil and keys[1] ~= nil
end
-- (a class book's quest: only with the book in your bags)
local function takes(id, info)
  local item = info.startItem or D.startItem and D.startItem[id]
  return not item or P.HasStartItem({ startItem = item })
end
local function isLib(s)
  if not s or s.type ~= "turnin" and s.type ~= "accept" or s.startItem or s.inside or s.run then return false end
  if not (s.point and s.point.dungeon and P.SameDungeon(s.point.dungeon, LB.AREA)) then return false end
  local info = s.quests and s.quests[1] and QS:Info(s.quests[1])
  if not info then return false end
  if s.type == "turnin" then return only(info.enders) end
  return only(info.givers) and takes(s.quests[1], info)
end
-- your focus can be handed in or picked up in the library now: that quest
local function focused()
  local f = (P.sync and P.sync.focus) or Q.char.focus
  local e, info = f and QS.log[f], f and QS:Info(f)
  if not info or QS:IsDone(f) then return nil end
  if e then return e.complete and only(info.enders) and f or nil end
  return only(info.givers) and takes(f, info) and QS:Available(f) and f or nil
end
-- (before a run's step takes in what stands in the same dungeon: the library you focused is an errand of its own)
function LB.Mark(steps)
  local f = focused()
  for _, s in ipairs(steps) do if f and s.quests and s.quests[1] == f and isLib(s) then s.lib = true end end
end
local function keyStep(kind, quest, level)
  local bank = kind == "bank"
  local name = keyName()
  local lines, point = {}, nil
  local function add(t) lines[#lines + 1] = "  " .. t end
  if bank then
    local here = P.Here and P.Here()
    for _, p in ipairs(Q.Books and Q.Books.BankerPoints and Q.Books.BankerPoints() or {}) do
      if here and p.i == here.i and (not point or D.Dist(p, here) < D.Dist(point, here)) then point = p end
    end
    add(c(DIM, L["It opens the north door and the library."]))
  else
    point = { i = LB.SOUTH.i, x = LB.SOUTH.x, y = LB.SOUTH.y, z = LB.SOUTH.z }
    add(c(DIM, L("You have no %s yet: it opens the north door and the library.", name)))
    add(c(DIM, L["Go in by the south door of the east wing: that one is open to everybody."]))
    add(c(DIM, L["In a group one key opens the doors for all of you: if somebody has it, skip this step."]))
  end
  local function say(n) if bank then return L("Take the %s out of your bank", n) end return L("Get the %s from Pusillin", n) end
  local task = { key = LB.TASK, lib = kind, text = say(c(GOLD, name)), short = say(name), lines = lines, tex = "Interface\\Icons\\INV_Misc_Key_14", quests = {} }
  local i = QS:Info(quest)
  return { type = "task", key = "task:" .. task.key, task = task, quests = {}, point = point, t = bank and 60 or 900, level = level,
    why = { L("Needed for %s", i and i.title or "?") } }
end
local TRAVEL = { fly = true, boat = true, hearth = true }
-- the finished route: the library's steps go to the north door, the key comes first. LB.leading: the quest the step you're on is about
function LB.Route(steps)
  local at
  for k, s in ipairs(steps) do
    if isLib(s) then
      at = at or k
      s.lib = true
      s.point = { i = LB.NORTH.i, x = LB.NORTH.x, y = LB.NORTH.y, z = LB.NORTH.z, dungeon = s.point.dungeon, key = s.point.key }
    end
  end
  local quest = at and steps[at].quests[1]
  LB.onRoute = quest
  LB.asked = nil
  if at and not P.later["task" .. LB.TASK] and not (Q.char.noTask and Q.char.noTask[LB.TASK]) then
    local k = LB.Key()
    LB.asked = k or "?"
    if k == "no" or k == "bank" then
      local to = at
      if k == "bank" then while to > 1 and TRAVEL[steps[to - 1].type] do to = to - 1 end end
      table.insert(steps, to, keyStep(k, quest, steps[at].level))
    elseif not k and (LB.tries or 0) < 5 then LB.tries = (LB.tries or 0) + 1; Q.Throttle("dmkey", 2, function() P:Replan(0) end) end
    if k then LB.tries = nil end
  end
  local lead
  for _, s in ipairs(steps) do if not TRAVEL[s.type] then lead = (s.lib or s.task and s.task.lib == "no") and quest or nil; break end end
  LB.leading = lead
  return steps
end
-- the key came (or went): the route again
Q:On("BAG_UPDATE_DELAYED", function()
  if not (LB.onRoute and LB.asked and Q.char and D:Ready()) or Q.RunGuide.inst then return end
  Q.Throttle("dmkeybag", 0.5, function() if LB.onRoute and LB.asked and (LB.Key() or "?") ~= LB.asked then P:Replan(0.2) end end)
end)
-- what the guide and the arrow say about the hand-in itself
function LB.Tip(s)
  if not (s and s.lib and s.npc and s.npc ~= "?") then return nil end
  return L("%s is in the library: go in by the north door of Dire Maul.", s.npc)
end

-- ------------------------------------------------------------------ inside: the run
-- a quest the library still has to do with: ready to hand in there, or to pick up there
local function open(id)
  local info, e = QS:Info(id), QS.log[id]
  if not info or QS:IsDone(id) then return false end
  if e then return e.complete and only(info.enders) or false end
  return only(info.givers) and takes(id, info) and QS:Available(id) or false
end
-- the run's notes: n.lib = the quest it's for, n.libFocus = it came with the focus, n.libAll[part] = "Do the bosses as well"
-- coming in at a door: what for. The route's step counts only when nothing has died in this run (a corpse run in a full clear), for you alone and
-- outside dungeon mode; a focus always does (Errand)
function LB.Enter()
  local RG = Q.RunGuide
  if RG.inst ~= LB.INST then return end
  local n = RG.State()
  n.ev["dm-ledge"], n.ev["get:" .. LB.KEY] = nil, nil
  n.libChase = nil
  n.guide = nil
  if n.lib and not open(n.lib) then n.lib, n.libFocus = nil, nil end
  local ok, group = pcall(IsInGroup or function() end)
  if LB.leading and open(LB.leading) and not n.lib and not (next(n.seen) or n.last) and not (ok and group) and not Q.char.dmode and not Q.char.farm then n.lib = LB.leading end
  LB.leading = nil
end
-- this part of the run is only for the library (the quest it's for), or nil
function LB.Errand(part)
  local RG = Q.RunGuide
  if RG.inst ~= LB.INST or not part or part.key ~= "East" and part.key ~= "North" then return nil end
  local n = RG.State()
  local f = focused()
  local other = (P.sync and P.sync.focus) or Q.char.focus
  if f then n.lib, n.libFocus = f, f
  -- (the focus on another quest, taken off, or the quest given up: a normal run again)
  elseif n.lib and other and other ~= n.lib then n.lib, n.libFocus, n.libGone = nil, nil, nil
  elseif n.lib and not QS:IsDone(n.lib) then
    -- (out of the log a moment before the game says it's handed in: looked at again after 5 seconds)
    local t = GetTime and GetTime() or 0
    local gone = not open(n.lib)
    if not gone then n.libGone = nil
    elseif not n.libGone or n.libGone > t then n.libGone = t; Q.After(5.5, function() if RG.On() then P:Build() end end) end
    if gone and t - n.libGone > 5 or not gone and n.lib == n.libFocus then n.lib, n.libFocus, n.libGone = nil, nil, nil end
  end
  if n.libAll and n.libAll[part.key] then return nil end
  return n.lib or nil
end
-- (chosen in the Menu: this wing's bosses too, or the library alone again)
function LB.Whole(on)
  local n, part = Q.RunGuide.State(), Q.RunGuide.Part()
  n.libAll = n.libAll or {}
  n.libAll[part.key] = on or nil
end
function LB.Choice()                              -- "all": you can go back to the library alone, "lib": it's an errand now, nil: neither
  if Q.RunGuide.inst ~= LB.INST then return nil end
  local n, part = Q.RunGuide.State(), Q.RunGuide.Part()
  local errand = LB.Errand(part)
  if n.libAll and n.libAll[part.key] then return n.lib and "all" or nil end
  return errand and "lib" or nil
end
-- EverArrow has you past the ogres already
local function past()
  local e = rawget(_G, "EverArrow")
  local DG = type(e) == "table" and rawget(e, "Dungeon")
  local st = type(DG) == "table" and DG.State and DG.State()
  local a = st and st.inst == LB.INST and st.anchor
  return a and a.y and a.x and a.y > 100 and a.x < 360 or false
end
-- the stops of this part: { fixed = in this order, extra = put in where it costs the least walking }, or nil: not an errand (or not this part)
function LB.Stops(part, hand, take)
  local quest = LB.Errand(part)
  local boss
  for _, b in ipairs(part.stops) do b.how = nil; if b.nid == 14354 then boss = b end end
  if not quest then return nil end
  local n = Q.RunGuide.State()
  local out = { fixed = {}, extra = {} }
  if part.key == "East" then
    local k = LB.Key()
    if not k then return nil end                  -- (not known yet: a normal run until it is)
    if k ~= "no" then return out end              -- (you have it: out again - LB.Leave)
    n.libChase = true
    if boss and not boss.dead then
      if not n.skip[boss.id] then
        boss.how = { L["He runs off when you talk to him: follow him and talk to him again. The fifth time he fights, with four imps."] }
        out.fixed[1] = boss
      end
    elseif not n.ev["get:" .. LB.KEY] then
      out.fixed[1] = { kind = "event", id = "e:get:" .. LB.KEY, get = LB.KEY, text = "", key = "c14354", spec = { id = "get:" .. LB.KEY } }
    end
    return out
  end
  local first                                    -- (what you came for, before the others who stand there)
  for _, x in ipairs({ { hand, "turnin", "t:" }, { take, "accept", "a:" } }) do
    for _, h in ipairs(x[1]) do
      if LB.KEEPERS[h.spot.key] then
        local q = { kind = x[2], id = x[3] .. h.id, qid = h.id, x = h.spot.x, y = h.spot.y, key = h.spot.key }
        local info = x[2] == "accept" and QS:Info(h.id)
        if n.skip[q.id] or info and not takes(h.id, info) then -- (left out of this run, or a book you don't have)
        elseif h.id == quest then first = q else out.extra[#out.extra + 1] = q end
      end
    end
  end
  if (first or #out.extra > 0) and not n.ev["dm-ledge"] and not past() then
    -- (one thing to do a step, numbered: user 2026-12-24 "it should expand with all the steps and steps should be numbered and clear to each
    -- step". The way as players' guides tell it: left railing, down to the ledge at the wall, along it, past the dogs, the key)
    local text = "Library skip: past the ogres"
    local q = first or out.extra[1]
    local who = D:Name(q.key)
    local name = (QS:Info(q.qid) or {}).title or D:Name("q" .. q.qid)
    out.fixed[1] = { kind = "event", id = "e:dm-ledge", text = text, x = LB.LEDGE.x, y = LB.LEDGE.y, spec = { id = "dm-ledge", do_ = text }, guide = {
      L["Stay on the upper floor. Wait until the ogre on patrol has walked away."],
      L["Go to the stairs ahead, a little to the left. Stop at the top."],
      L["Jump onto the railing on the left side of the stairs."],
      L["From the railing, jump down to the left, onto the ledge against the wall. Don't walk down the stairs: the ogres at the bottom attack."],
      L["Follow the wall on your left. Let the dogs walk past first: they see you even in stealth."],
      L("Go down the steps to the library door and open it with the %s.", keyName()) },
      last = L("Go on into the library: %s", L(q.kind == "turnin" and "Turn in %s to %s" or "Accept %s from %s", name, who)),
      note = L["Attacked? Run back out of the dungeon and try again."] }
  end
  out.fixed[#out.fixed + 1] = first
  return out
end
-- nothing left to do in the east wing: the text of the way out, and the door (nil: the one you came by)
function LB.Leave(part)
  if part.key ~= "East" or not LB.Errand(part) then return nil end
  local k = LB.Key()
  if k == "bank" then return L("Your %s is in your bank: head out and fetch it", keyName()) end
  if k ~= "have" then return nil end
  -- (Pusillin ends deep in the wing: from there the south door is the nearest)
  return L("You have the %s: head out and go round to the north door", keyName()), Q.RunGuide.State().libChase and LB.OUT or nil
end
