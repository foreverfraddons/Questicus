-- Questicus quest state: which quests this character can do, what is in the log, what is done,
-- and rough XP numbers for planning.
local Q = Questicus
local L = Q.L
local QS = {}
QS.cache = {}          -- (here at load: ReadLog uses it on non-English clients before the first BuildPool)
Q.Quests = QS
local D = Q.Data

QS.done = {}      -- [questID] = true (turned in)
QS.log = {}       -- [questID] = { title, level, complete, failed, objectives = {...} }
QS.logCount = 0

-- zoneOrSort values (QuestieDB) for quest categories
local CLASS_SORT = { [-61] = "WARLOCK", [-81] = "WARRIOR", [-82] = "SHAMAN", [-141] = "PALADIN", [-161] = "MAGE",
  [-162] = "ROGUE", [-261] = "HUNTER", [-262] = "PRIEST", [-263] = "DRUID" }
local PROF_SORT = { [-24] = 1, [-101] = 1, [-121] = 1, [-181] = 1, [-182] = 1, [-201] = 1, [-264] = 1, [-304] = 1,
  [-324] = 1, [-371] = 1, [-373] = 1 }
local SEASONAL_SORT = { [-22] = 1, [-284] = 1, [-364] = 1, [-366] = 1, [-367] = 1, [-368] = 1, [-369] = 1, [-370] = 1,
  [-374] = 1, [-375] = 1, [-376] = 1, [-1001] = 1, [-1002] = 1, [-1003] = 1, [-1005] = 1 }
local SKIP_SORT = { [-25] = 1, [-344] = 1, [-365] = 1, [-241] = 1 }   -- battlegrounds, legendary, AQ war, tournament
-- dungeon / raid areas
local DUNGEON = { [1581] = 1, [717] = 1, [718] = 1, [719] = 1, [721] = 1, [491] = 1, [722] = 1, [796] = 1, [1337] = 1,
  [2100] = 1, [1176] = 1, [1417] = 1, [1584] = 1, [1583] = 1, [2557] = 1, [2017] = 1, [2057] = 1, [209] = 1, [2437] = 1 }
local RAID = { [2717] = 1, [2677] = 1, [3428] = 1, [3429] = 1, [1977] = 1, [2159] = 1, [3456] = 1 }
QS.DUNGEON, QS.RAID = DUNGEON, RAID

-- classic XP needed for each level (1 -> 2 is [1])
local XP_TO_LEVEL = { 400, 900, 1400, 2100, 2800, 3600, 4500, 5400, 6500, 7600, 8800, 10100, 11400, 12900, 14400, 16000,
  17700, 19400, 21300, 23200, 25200, 27300, 29400, 31700, 34000, 36400, 38900, 41400, 44300, 47400, 50800, 54500,
  58600, 62800, 67100, 71600, 76100, 80800, 85700, 90700, 95800, 101000, 106300, 111800, 117500, 123200, 129100,
  135100, 141200, 147500, 153900, 160400, 167100, 173900, 180800, 187900, 195000, 202300, 209800 }
function QS.XPToLevel(lv) return XP_TO_LEVEL[lv] or 220000 end

-- estimated quest XP (no XP data in the databases): classic curve with the gray-quest penalty
function QS.QuestXP(qlvl, plvl)
  qlvl = math.max(1, qlvl or plvl)
  local xp = 45 * qlvl + 1.2 * qlvl * qlvl
  local diff = plvl - qlvl
  if diff >= 10 then xp = xp * 0.1
  elseif diff > 5 then xp = xp * (1 - 0.2 * (diff - 5)) end
  return xp
end
-- real rewards from ForeverDB (table qrw: money, full XP, choice items, fixed items); XP gets the
-- same grey-quest penalty the game applies. Falls back to the estimate when the quest has no data.
local function penalty(qlvl, plvl)
  local diff = plvl - (qlvl or plvl)
  if diff >= 10 then return 0.1 elseif diff > 5 then return 1 - 0.2 * (diff - 5) end
  return 1
end
-- Rewards: what WoW Forever itself says always wins (Record.lua: the quest log right now, the quest
-- windows and turn-ins recorded on this account, everyone's recordings in ForeverDB's qinfo). ForeverDB's
-- base table (qrw, classic dumps) only fills what the game hasn't shown yet.
-- quests ForeverDB has no rewards for yet: the Horde paladin's weapon chain (money, full XP, choices, fixed; read from
-- outof.games' WoW: Forever database, 2026-12-23). ForeverDB's own row wins as soon as there is one
local REW = {
  [91858] = { 350, 440 }, [91859] = { 350, 440 }, [91860] = { 350, 440 }, [91861] = { 0, 440 }, [91862] = { 1400, 1750 },
  [96204] = { 1400, 1750 }, [95034] = { 0, 200 }, [95036] = { 0, 1750 }, [95111] = { 0, 1000 }, [95125] = { 0, 1000 },
  [95126] = { 0, 1000 }, [95140] = { 4000, 2650, nil, { 267369 } },
}
-- ForeverDB's row for a quest. Its quests from level 50 up that nobody has recorded yet carry too much XP: twice the real
-- one at 51, four times at 52, 6 at 53, 8 at 54, ten times from 55 on (found by comparing old rows with what the game gave
-- players since: 53 of 56). TINY: small ones that look like normal quests. A recorded quest has the game's own number
local DIV = { [50] = 4, [51] = 2, [52] = 4, [53] = 6, [54] = 8 }
local TINY = { [52] = { [2000] = true, [5000] = true }, [53] = { [3200] = true }, [54] = { [4300] = true }, [55] = { [5500] = true },
  [56] = { [5750] = true }, [57] = { [6000] = true }, [58] = { [6250] = true }, [59] = { [6500] = true }, [60] = { [6500] = true } }
local RIGHT = { [9257] = true, [7065] = true }        -- (nothing says these two are wrong)
local rows, rowsFor = {}, nil
local function baseRow(id)
  local t = D.db and D.db.qrw
  if not t then return REW[id] end
  if rowsFor ~= t then rows, rowsFor = {}, t end
  local b, own = t[id], REW[id]
  if b and own then
    -- (only a part of it recorded: the rest from here)
    rows[id] = rows[id] or { (b[1] or 0) > 0 and b[1] or own[1], (b[2] or 0) > 0 and b[2] or own[2], b[3] or own[3], b[4] or own[4] }
    return rows[id]
  end
  if not b then return own end
  local q = D:Quest(id)
  local lv, xp = q and q[2] or 0, b[2] or 0
  if lv >= 50 and xp > 0 and not RIGHT[id] and not (D.db.qinfo and D.db.qinfo[id] and D.db.qinfo[id].xb)
    and (xp > 1.55 * QS.QuestXP(lv, lv) or TINY[lv] and TINY[lv][xp]) then
    rows[id] = rows[id] or { b[1], math.floor(xp / (DIV[lv] or 10) + 0.5), b[3], b[4] }
    return rows[id]
  end
  return b
end
-- is what a quest pays known (not only guessed)?
function QS.RewardKnown(id) return baseRow(id) ~= nil or (Q.Record and (Q.Record.GameMoney(id) or Q.Record.GameItems(id)) ~= nil) or false end
local rewCache, rewVer = {}, -1
function QS.Rewards(id)
  local R = Q.Record
  local base = baseRow(id)
  if not R then return base end
  if rewVer ~= R.ver then wipe(rewCache); rewVer = R.ver end
  local hit = rewCache[id]
  if hit ~= nil then return hit or nil end
  local ch, rw = R.GameItems(id)
  local money = R.GameMoney(id)
  local full = R.GameXP(id, 0)              -- level 0: never live, the full value (no grey penalty)
  local r = base
  if ch or rw or money or full then
    r = { money or (base and base[1]) or 0, full or (base and base[2]) or 0, ch or (base and base[3]),
      rw or (base and base[4]) }
    if r[3] and #r[3] == 0 then r[3] = nil end
    if r[4] and #r[4] == 0 then r[4] = nil end
  end
  rewCache[id] = r or false
  return r
end
-- XP for a player of level plvl. Returns xp, known (real data, not the estimate), fromGame
function QS.RewardXP(id, plvl)
  local R = Q.Record
  local g = R and R.GameXP(id, plvl)
  if g then return g, true, true end
  local q = D:Quest(id)
  local base = baseRow(id)
  if base and base[2] and base[2] > 0 then return math.floor(base[2] * penalty(q and q[2], plvl)), true end
  -- what someone really got for it at another level (your own turn-ins, any character)
  local rec = Q.Learn and Q.Learn:RecordedXP(id, plvl)
  if rec then return rec, true, true end
  return math.floor(QS.QuestXP(q and q[2] or plvl, plvl)), false
end
function QS.RewardMoney(id)
  local R = Q.Record
  local g = R and R.GameMoney(id)
  if g then return g end
  local base = baseRow(id)
  return base and base[1] or 0
end

-- highest level that is grey (no XP to speak of) for a player of level plvl
function QS.GreyLevel(plvl)
  if plvl <= 5 then return 0 end
  if plvl <= 39 then return plvl - 5 - math.floor(plvl / 10) end
  if plvl <= 59 then return plvl - 1 - math.floor(plvl / 5) end
  return plvl - 9
end

-- XP for one kill of a mob of level mlvl
function QS.KillXP(mlvl, plvl)
  local base = plvl * 5 + 45
  local d = (mlvl or plvl) - plvl
  if d >= 0 then return base * (1 + 0.05 * math.min(d, 4)) end
  local gray = plvl <= 5 and 0 or (plvl <= 39 and plvl - 5 - math.floor(plvl / 10) or plvl - 1 - math.floor(plvl / 5))
  if mlvl <= gray then return 0 end
  return base * (1 + d / 20)
end

-- ------------------------------------------------------------------ completed / log
function QS:ReadDone()
  local t = {}
  if C_QuestLog and C_QuestLog.GetAllCompletedQuestIDs then
    for _, id in ipairs(C_QuestLog.GetAllCompletedQuestIDs() or {}) do t[id] = true end
  elseif GetQuestsCompleted then
    GetQuestsCompleted(t)
  end
  QS.done = t
end

function QS:IsDone(id) return QS.done[id] or false end

function QS:ReadLog()
  local log, n = {}, 0
  if C_QuestLog and C_QuestLog.GetNumQuestLogEntries then
    for i = 1, (C_QuestLog.GetNumQuestLogEntries()) do
      local info = C_QuestLog.GetInfo(i)
      if info and not info.isHeader and info.questID and info.questID > 0 then
        local id = info.questID
        local e = { title = info.title, level = info.level, index = i }
        e.complete = C_QuestLog.IsComplete and C_QuestLog.IsComplete(id) or false
        e.failed = C_QuestLog.IsFailed and C_QuestLog.IsFailed(id) or false
        e.objectives = C_QuestLog.GetQuestObjectives and C_QuestLog.GetQuestObjectives(id) or {}
        log[id] = e
        n = n + 1
      end
    end
  elseif GetNumQuestLogEntries then
    for i = 1, (GetNumQuestLogEntries()) do
      local title, level, _, header, _, complete, _, id = GetQuestLogTitle(i)
      if not header and id then
        local e = { title = title, level = level, index = i, complete = complete == 1, failed = complete == -1, objectives = {} }
        for o = 1, (GetNumQuestLeaderBoards(i) or 0) do
          local text, typ, finished = GetQuestLogLeaderBoard(o, i)
          e.objectives[o] = { text = text, type = typ, finished = finished }
        end
        log[id] = e
        n = n + 1
      end
    end
  end
  -- (just finished: what kept it off the route - its kind turned off - doesn't keep it from being handed in, see Info)
  local was = QS.log or {}
  QS.log, QS.logCount = log, n
  for id, e in pairs(log) do
    if e.complete and not (was[id] and was[id].complete) then
      if QS.cache[id] == false then QS.cache[id] = nil end
      if Q.Planner and Q.Planner.ForgetMeta then Q.Planner.ForgetMeta(id) end
    end
  end
  -- (gone from the log, or not finished any more: judged by your settings again)
  for id, e in pairs(was) do
    if e.complete and not (log[id] and log[id].complete) then
      QS.cache[id] = nil
      if Q.Planner and Q.Planner.ForgetMeta then Q.Planner.ForgetMeta(id) end
    end
  end
  -- another language: the titles in your log are the quest names to show (and to search by)
  if not D.ENGLISH then
    for id, e in pairs(log) do
      if type(e.title) == "string" and not Q.Secret(e.title) then
        D.LearnName("q", id, e.title)
        local c = QS.cache[id]
        if c then c.title = e.title end
      end
    end
  end
end

function QS.MaxLog()
  if C_QuestLog and C_QuestLog.GetMaxNumQuestsCanAccept then return C_QuestLog.GetMaxNumQuestsCanAccept() end
  return MAX_QUESTLOG_QUESTS or 20
end

-- ------------------------------------------------------------------ static filters
-- Quests this character could ever take with the chosen preferences: race, class, faction of the
-- quest giver, categories. Built once per login / survey change.
local function giverOK(key, fac)
  if key:sub(1, 1) ~= "c" then return true end
  local f = D:Faction(tonumber(key:sub(2)))
  return not f or f == "AH" or f == fac
end

-- ------------------------------------------------------------------ races
-- Can this character's race take a quest with this race mask? The classic races go by their bit.
-- WoW Forever's own races (Skyborne ...) have race ids the quest data doesn't always list (a "Horde"
-- quest is 178 + bit 34, an "Alliance" one 77 + bit 33): a quest open to every classic race of your
-- faction is open to you too.
local FACTION_RACES = { A = { 1, 3, 4, 7 }, H = { 2, 5, 6, 8 } }
-- (the Skyborne are races 95 - Alliance - and 96 - Horde - in the game, and bits 33 and 34 in the data: without this their own quests -
-- Zephras Isle's class chains, the druids' Windborne Cat Spirit - were nobody's)
local SKYBORNE = { [95] = 33, [96] = 34, A = 33, H = 34 }
function QS.RaceOK(mask, race, faction)
  if not mask or mask == 0 then return true end
  race = race or Q.player.race
  if race and race >= 1 and race <= 8 then return Q.HasBit(mask, race) end
  if race and race > 0 and Q.HasBit(mask, SKYBORNE[faction or Q.player.faction or ""] or SKYBORNE[race] or race) then return true end
  local fr = FACTION_RACES[faction or Q.player.faction or ""]
  if not fr then
    -- no faction yet (a Skyborne before choosing one): quests open to every classic race
    for r = 1, 8 do if not Q.HasBit(mask, r) then return false end end
    return true
  end
  for _, r in ipairs(fr) do if not Q.HasBit(mask, r) then return false end end
  return true
end

-- Is a quest yours: your race, your class, and of two chains that teach the same the one that is yours (ClassData.lua)? One that is in
-- your log or done is, whatever the data says: the game gave it to you.
local function had(id) return QS.log and QS.log[id] or QS.done and QS.done[id] end
function QS.Mine(id, x)
  if had(id) then return true end
  x = x or D:QuestExtra(id) or {}
  local p = Q.player
  if not QS.RaceOK(x[1], p.race, p.faction) or not Q.HasBit(x[2], p.classID) or not D.MyWay(id) then return false end
  -- (one that only sends you to another: no use when that other one isn't yours. Halgar's Summons for a troll)
  local to = type(x[6]) == "number" and x[6] > 0 and x[6] ~= id and x[6] or nil
  if to and not had(to) then
    local y = D:QuestExtra(to)
    if y and (not QS.RaceOK(y[1], p.race, p.faction) or not Q.HasBit(y[2], p.classID) or not D.MyWay(to)) then return false end
  end
  return true
end

-- Race or faction changed while playing (a Skyborne choosing Horde or Alliance, a race / faction
-- change): read them again and work out again which quests, quest givers, flight masters, bankers
-- and vendors are yours. (Questicus reads race and faction at login; they used to stay as they were.)
local lastRF
local function raceCheck()
  if not Q.ReadPlayer then return end
  local p = Q.player or {}
  local before = lastRF or ((p.race or 0) .. ":" .. (p.faction or "?"))
  Q:ReadPlayer()
  p = Q.player or {}
  local now = (p.race or 0) .. ":" .. (p.faction or "?")
  lastRF = now
  if before ~= now and QS.pool then
    wipe(QS.cache)
    if QS.ResetEver then QS.ResetEver() end      -- ("could ever take" is per faction too - rule)
    QS:BuildPool()
    Q:Send("QC_FACTION_CHANGED", p.race, p.faction)
    local P = Q.Planner
    if P then
      if P.Reset then P:Reset() end
      if P.BuildAsync then P:BuildAsync() end
    end
  end
end
QS.RaceCheck = raceCheck
Q:On("NEUTRAL_FACTION_SELECT_RESULT", function() Q.After(1, raceCheck) end)
Q:On("UNIT_FACTION", function(unit) if unit == "player" then Q.After(1, raceCheck) end end)
Q:On("PLAYER_ENTERING_WORLD", function() Q.After(2, raceCheck) end)

-- ------------------------------------------------------------------ professions
-- the skill lines you know, [skillLine] = rank. nil when the game doesn't tell (then nothing is
-- filtered by profession)
local SKILL_IDS = { Alchemy = 171, Blacksmithing = 164, Enchanting = 333, Engineering = 202, Herbalism = 182,
  Leatherworking = 165, Mining = 186, Skinning = 393, Tailoring = 197, Cooking = 185, ["First Aid"] = 129,
  Fishing = 356, Jewelcrafting = 755, Inscription = 773, Lockpicking = 633 }
local skills
function QS.Skills()
  if skills ~= nil then return skills or nil end
  -- (answered: the game told, and there may be none)
  local out, any, answered = {}, false, false
  if GetProfessions and GetProfessionInfo then
    local ok, a, b, c, d, e, f = pcall(GetProfessions)
    if ok then
      answered = true
      for _, i in pairs({ a, b, c, d, e, f }) do
        local ok2, _, _, rank, _, _, _, line = pcall(GetProfessionInfo, i)
        if ok2 and line then out[line] = rank or 1; any = true end
      end
    end
  end
  if not any and GetNumSkillLines and GetSkillLineInfo then
    local ok, n = pcall(GetNumSkillLines)
    for i = 1, (ok and n or 0) do
      local ok2, name, header, _, rank = pcall(GetSkillLineInfo, i)
      if ok2 and name and not header and SKILL_IDS[name] then out[SKILL_IDS[name]] = rank or 1; any = true end
      if ok2 and name and not header then any = true end
    end
  end
  skills = (any or answered) and out or false
  return skills or nil
end
-- x[14] = { skill line, rank needed } (or just the skill line)
function QS.HasSkill(req)
  local have = QS.Skills()
  if not have then return true end
  local line, rank = req, 1
  if type(req) == "table" then line, rank = req[1], req[2] or 1 end
  if not line then return true end
  return (have[line] or 0) >= (rank or 1)
end
Q:On("SKILL_LINES_CHANGED", function()
  local old = skills
  skills = nil
  local new = QS.Skills()
  local function sig(t) local k = {} for l in pairs(t or {}) do k[#k + 1] = l end table.sort(k) return table.concat(k, ",") end
  if old ~= nil and sig(old or nil) ~= sig(new) then
    -- a profession learned / dropped: its quests (Camping 101 ...) come / go
    wipe(QS.cache)
    if QS.pool and QS.BuildPool then QS:BuildPool() end
    if Q.Planner and Q.Planner.BuildAsync then Q.Planner:BuildAsync() end
  end
end)

-- An old version of a quest the game replaced: a quest with no details in ForeverDB (no zone, chain,
-- objectives ...) while another quest with the same name has them - e.g. Deadwood of the North 6221
-- from Grazle (the game's is 8461 from Nafien), Timbermaw Ally 6131, Winterfall Activity 6241.
local withDetails
function QS.Replaced(id)
  if D:QuestExtra(id) then return false end
  if not withDetails then
    withDetails = {}
    for qid, q in pairs(D.db and D.db.quest or {}) do
      if q[1] and D.db.qx and D.db.qx[qid] then withDetails[q[1]] = true end
    end
  end
  local q = D:Quest(id)
  return q and q[1] and withDetails[q[1]] == true or false
end

-- a reputation hand-in rather than a quest: rewards reputation, no creatures or objects to do, and every item
-- is cloth handed in where it was taken (the cities' cloth donations), or it's for a battleground faction
-- (marks of honor, insignia)
local PVP_REP = { [509] = true, [510] = true, [729] = true, [730] = true, [889] = true, [890] = true }
function QS.RepTurnIn(id, x)
  x = x or D:QuestExtra(id) or {}
  -- (a class quest never is: the Horde paladins' A Lesson in Divinity asks for linen and gives reputation)
  if CLASS_SORT[x[11] or 0] then return false end
  local rep = x[15]
  if type(rep) ~= "table" or x[8] or x[9] or not x[10] or #x[10] == 0 then return false end
  for i = 1, #rep, 2 do if PVP_REP[rep[i]] then return true end end
  for _, it in ipairs(x[10]) do
    local t = D:Item(it)
    if not (t and t[5] == 7 and t[6] == 5) then return false end   -- (trade goods: cloth)
  end
  local g, e = D:Givers(id) or {}, D:Enders(id) or {}
  if #g == 0 or #g ~= #e then return false end
  local s = {}
  for _, k in ipairs(g) do s[k] = true end
  for _, k in ipairs(e) do if not s[k] then return false end end
  return true
end

-- repeatable quests a class chain starts with (a paladin's Tome of Divinity: taken again if you lose the book): the quests
-- they open, { [id] = { ids } }. They're routed like any other quest until one of those is yours
local opens, opensFor
function QS.Opens(id)
  if not opens or opensFor ~= D.db.qx then
    opens, opensFor = {}, D.db.qx
    for q, x in pairs(D.db.qx or {}) do
      if CLASS_SORT[x[11] or 0] and not (x[13] and x[13] % 2 == 1) then
        for _, l in ipairs({ x[3] or {}, x[4] or {} }) do
          for _, pre in ipairs(l) do
            pre = math.abs(pre)
            local y = D.db.qx[pre]
            if y and CLASS_SORT[y[11] or 0] == CLASS_SORT[x[11]] and y[13] and y[13] % 2 == 1 then opens[pre] = opens[pre] or {}; table.insert(opens[pre], q) end
          end
        end
      end
    end
  end
  return opens[id]
end
-- a quest of a raid (not routed)
function QS.OfRaid(sort) return type(sort) == "number" and (RAID[sort] or D.RAID_AREA[sort]) and true or false end
function QS:Info(id)
  local c = QS.cache[id]
  if c ~= nil then return c or nil end
  QS.cache[id] = false
  local q = D:Quest(id)
  if not q then return end
  -- (unless it's the one in your quest log / done: then the game has it after all)
  if (QS.Replaced(id) or D.Moved(id)) and not (QS.log and QS.log[id]) and not (QS.done and QS.done[id]) then return end
  local x = D:QuestExtra(id) or {}
  local p, pr = Q.player, Q.prefs
  -- title: in the client's language when known (the quest log, the game's quest cache); etitle: English
  local info = { id = id, title = (not D.ENGLISH and D:LocalName("q" .. id)) or q[1] or (L["Quest "] .. id),
    etitle = q[1], level = q[2] or q[3] or 1, min = q[3] or 1, x = x }
  -- race / class / which of two chains
  if not QS.Mine(id, x) then return end
  local sort = x[11]
  -- (finished, in your log: only the hand-in is left, whatever kinds of quests you turned off. User 2026-12-24, Camping 101: Mining
  -- "ready for turn-in" in the Undercity and never on the route)
  local fin = QS.log and QS.log[id] and QS.log[id].complete and true or false
  -- secrets / hidden collectibles: their own rules (Secrets.lua) - no category or repeatable filter,
  -- and the level they're worth doing at instead of the database's (a "level 60" torch in Duskwood)
  local secret = Q.Secrets and Q.Secrets.Is(id)
  -- (secrets mode: every quest of a listed secret gets the same filter rules)
  local listed = secret or (Q.char and Q.char.xmode and Q.Secrets and Q.Secrets.Listed and Q.Secrets.Listed(id))
  if listed then
    info.secret = secret
    local lv = Q.Secrets.LEVEL and Q.Secrets.LEVEL[id]
    if lv then info.level = lv end
    -- (a category like "Special" doesn't keep a secret out; a class quest's category still counts. The old
    -- `x and nil or sort` always gave sort back, so WRIGGLE. and other "Special" secrets never routed)
    -- (only in secrets mode: normal / Completionist routes keep their behaviour)
    if sort and sort < 0 and not CLASS_SORT[sort] and Q.char and Q.char.xmode then sort = nil end
  end
  -- (one of the hidden secrets is known, whatever its category: Secrets.lua keeps it out of the route itself. CLUCK! CLUCK! is "Special" in ForeverDB now)
  if sort and sort < 0 and Q.Secrets and Q.Secrets.HIDDEN and Q.Secrets.HIDDEN[id] then sort = nil end
  if sort and sort < 0 then
    if CLASS_SORT[sort] then
      if CLASS_SORT[sort] ~= p.class or (not pr.classQuests and not listed and not fin) then return end
      info.class = true
    elseif PROF_SORT[sort] then
      -- (cooking has its own tile, Planner's OptedOut asks it: with "Profession quests" left out no cooking quest ever came, whatever its tile said)
      if sort ~= -304 and not pr.profQuests and not fin then return end
      info.prof = true
    elseif SEASONAL_SORT[sort] and not (Q.Events and Q.Events.Of(id)) then
      if not pr.seasonal and not fin then return end
      info.seasonal = true
    elseif SKIP_SORT[sort] and not fin then
      return
    end
  elseif sort and (RAID[sort] or D.RAID_AREA[sort]) then
    return
  elseif sort and (DUNGEON[sort] or D:Dungeon(sort)) then
    info.dungeon = sort                  -- quest of a dungeon (its area id); routing decides below
  end
  -- holiday / world event quests (Events.lua): kept out of the normal route, event mode routes them
  local ev = Q.Events and Q.Events.Of(id)
  if ev then info.event = ev; info.seasonal = true end
  if x[14] and not pr.profQuests and not fin and (type(x[14]) == "table" and x[14][1] or x[14]) ~= 185 then return end      -- needs a profession skill
  -- ... that you have (Camping 101 for each profession: only yours)
  if x[14] and not QS.HasSkill(x[14]) and not fin then return end
  if Q.Secrets and Q.Secrets.HIDDEN and Q.Secrets.HIDDEN[id] then listed = listed or true end
  if x[13] and x[13] % 2 == 1 and not listed and QS.Opens(id) then info.opens = QS.Opens(id)
  elseif x[13] and x[13] % 2 == 1 and not listed then                    -- repeatable
    if not pr.repeatable and not fin then return end
    info.repeatable = true
  end
  -- reputation turn-ins (cloth donations, battleground marks): one-time in the database, so no repeatable
  -- flag, but nothing to quest for - with the repeatable ones (one already in your log stays)
  if not listed and not info.repeatable and QS.RepTurnIn(id, x) and not (QS.log and QS.log[id]) then
    if not pr.repeatable then return end
    info.repeatable = true
  end
  if x[6] and pr.breadcrumbs == "skip" and not fin then return end
  -- givers the player can talk to
  local givers = {}
  for _, k in ipairs(D:Givers(id) or {}) do if giverOK(k, p.faction) then givers[#givers + 1] = k end end
  info.startItem = D.startItem[id]
  if #givers == 0 and not info.startItem then return end
  info.givers = givers
  local enders = {}
  for _, k in ipairs(D:Enders(id) or {}) do if giverOK(k, p.faction) then enders[#enders + 1] = k end end
  info.enders = enders
  if #enders == 0 then return end
  -- elite objectives = group quest
  for _, c in ipairs(x[8] or {}) do
    local n = D:NPC(c)
    if n and (n[5] or 0) >= 1 then info.elite = true end
  end
  -- elite quests stay in the pool: Planner.Excluded leaves them out for "solo only" (dungeon mode
  -- still needs them)
  info.breadcrumbFor = x[6]
  info.rep = x[15] ~= nil
  QS.cache[id] = info
  return info
end

-- the whole chain a quest is part of, in order (earlier ones via prerequisites, later via "next")
function QS:Chain(id)
  local back, seen = {}, { [id] = true }
  local cur = id
  for _ = 1, 25 do
    local x = D:QuestExtra(cur) or {}
    local pre = (x[3] and x[3][1]) or (x[4] and x[4][1]) or (QS.prevOf and QS.prevOf[cur] and QS.prevOf[cur][1])
    if pre and pre < 0 then pre = -pre end
    if not pre or seen[pre] or not QS:CanEverTake(pre) then break end   -- (the other faction's part isn't yours)
    seen[pre] = true
    table.insert(back, 1, pre)
    cur = pre
  end
  local out = back
  out[#out + 1] = id
  cur = id
  for _ = 1, 25 do
    local x = D:QuestExtra(cur) or {}
    local nx = x[7]
    if not nx or seen[nx] or not D:Quest(nx) or not QS:CanEverTake(nx) then break end
    seen[nx] = true
    out[#out + 1] = nx
    cur = nx
  end
  return out
end
local function money(c)
  c = math.floor(c or 0)
  local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  local t = {}
  if g > 0 then t[#t + 1] = g .. "g" end
  if s > 0 then t[#t + 1] = s .. "s" end
  if k > 0 or #t == 0 then t[#t + 1] = k .. "c" end
  return table.concat(t, " ")
end
QS.MoneyText = money
-- for any quest tooltip: what the quest says to do (the line under its title in the quest log)
-- and its quest id, added to the lines `t` (returns t)
function QS:TipExtra(id, t, noId, noHow)
  t = t or {}
  if not id then return t end
  local how = not noHow and Q.Guide and Q.Guide.HowText and Q.Guide.HowText(id)
  if how then t[#t + 1] = "|cffffd100" .. L["Objective:"] .. "|r " .. how end
  if not noId then t[#t + 1] = "|cff808080" .. L["Quest ID:"] .. " " .. id .. "|r" end
  return t
end
-- the quest in your log with this title (for tooltips that only know the name)
function QS:IdByTitle(title)
  for id, e in pairs(QS.log or {}) do if e.title == title then return id end end
end
-- an item's name in its quality colour (with its icon), for tooltips
function QS.ItemText(it)
  local name, _, q = Q.GetItemInfo(it)
  local icon = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(it)) or (GetItemIcon and GetItemIcon(it))
  name = name or D:Name("i" .. it) or ("item " .. it)
  local col = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q] and ITEM_QUALITY_COLORS[q].hex or "|cffffffff"
  return (icon and ("|T" .. icon .. ":12|t ") or "") .. col .. name .. "|r"
end
-- ForeverDB's collector is on (doing a quest teaches the database what it still lacks)
function QS.Collecting()
  local C = rawget(_G, "DBCollector")
  if not (type(C) == "table" and C.Enabled) then return false end
  local ok, on = pcall(C.Enabled, C)
  return ok and on == true
end
-- ForeverDB B-5: what the database still lacks about a quest (gaps "q<id>": g giver, e ender, s / t their spots,
-- x details, n title) - with the collector on, doing it fills those in
function QS.Learning(id)
  local g = D.db and D.db.gaps and D.db.gaps["q" .. tostring(id)]
  return type(g) == "string" and g ~= "" and QS.Collecting()
end
-- ForeverDB B-5: the lines qflag explains a quest with (why it may not be offered, or how it behaves). Not "u"
-- (never in the game): ForeverDB gives it to real WoW Forever quests too (Blackmaw Pouches, CLUCK! ...)
function QS.FlagLines(id)
  local out = {}
  local fl = D.db and D.db.qflag and D.db.qflag[id]
  -- (repeatable: ForeverDB's "p", or what Questicus knows itself - reputation hand-ins ForeverDB doesn't flag)
  local rep = (type(fl) == "string" and fl:find("p", 1, true)) or (QS:Info(id) or {}).repeatable
  -- (an unsolved secret's quest: not on the route until it's in your log - T-0025 / T-0028)
  if Q.Secrets and Q.Secrets.Hidden and Q.Secrets.Hidden(id) then
    out[#out + 1] = L["Secret: its giver only shows up under conditions nobody has found yet - see the Secrets window"]
  end
  if type(fl) ~= "string" then
    if rep then out[#out + 1] = L["Repeatable"] end
    return out
  end
  if fl:find("b", 1, true) then out[#out + 1] = L["Breadcrumb: it only sends you on to another quest - fine to skip"] end
  if fl:find("x", 1, true) then
    local x = D.db.qx and D.db.qx[id]
    local names, seen = {}, {}
    for _, o in ipairs(type(x) == "table" and type(x[5]) == "table" and x[5] or {}) do
      local oq = tonumber(o) and math.abs(tonumber(o))
      if oq and oq ~= id and #names < 3 then
        local q = D:Quest(oq)
        local nm = (QS:Info(oq) or {}).title or (q and q[1]) or tostring(oq)
        if not seen[nm] then seen[nm] = true; names[#names + 1] = nm end   -- (each faction's copy: one name)
      end
    end
    out[#out + 1] = #names > 0 and L("One of a group: taking it closes %s", table.concat(names, ", "))
      or L["One of a group: taking it closes the others"]
  end
  if fl:find("e", 1, true) then out[#out + 1] = L["Only during a game event"] end
  if fl:find("n", 1, true) then out[#out + 1] = L["Nobody is known to start it yet"] end
  if rep then out[#out + 1] = L["Repeatable"] end
  return out
end
-- tooltip lines for a quest you could pick up: level, XP, money, the chain it's in
function QS:QuestTip(id, giverName, footer, iconsOnly)   -- iconsOnly: rewards as icons (the tracker)
  local info = QS:Info(id)
  local q = D:Quest(id)
  local title = (info and info.title) or (q and q[1]) or (L["Quest "] .. id)
  local lv = (info and info.level) or (q and q[2]) or 0
  local lines = { ("%s  [%d]"):format(title, lv) }
  local xp = QS.RewardXP(id, Q.player.level)
  local m = QS.RewardMoney(id)
  lines[#lines + 1] = ("%d XP%s"):format(xp or 0, (m and m > 0) and ("   " .. money(m)) or "")
  if giverName then lines[#lines + 1] = L["From "] .. giverName end
  QS:TipExtra(id, lines, true)             -- the objective, with the chain under it
  local chain = QS:Chain(id)
  if #chain > 1 then
    local parts = {}
    for i, cid in ipairs(chain) do
      local cq = D:Quest(cid)
      local t = cq and cq[1] or tostring(cid)
      if cid == id then t = "|cffffffff[" .. t .. "]|r"
      elseif QS.done[cid] then t = "|cff7fdc5a" .. t .. "|r"
      else t = "|cffb79f80" .. t .. "|r" end
      parts[i] = t
    end
    lines[#lines + 1] = L("Chain (%d of %d): ", (function() for i, c in ipairs(chain) do if c == id then return i end end end)() or 1, #chain)
      .. table.concat(parts, " > ")
  end
  -- what you get: this quest's items, and the ones the chain ends with
  local function items(qid)
    local r = QS.Rewards(qid)
    local t = {}
    for _, k in ipairs({ 3, 4 }) do for _, it in ipairs(r and r[k] or {}) do t[#t + 1] = it end end
    if #t == 0 then for _, it in ipairs(D.rewards and D.rewards[qid] or {}) do t[#t + 1] = it end end
    return t
  end
  local own, last = items(id), chain[#chain]
  local fin = (#chain > 1 and last ~= id) and items(last) or {}
  local function names(list)
    local p = {}
    if iconsOnly then
      for _, it in ipairs(list) do
        local ic = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(it)) or (GetItemIcon and GetItemIcon(it)) or 134400
        p[#p + 1] = "|T" .. ic .. ":18|t"
      end
      return table.concat(p, " ")
    end
    for i, it in ipairs(list) do if i <= 6 then p[#p + 1] = QS.ItemText(it) end end
    return table.concat(p, ", ") .. (#list > 6 and (" +" .. (#list - 6)) or "")
  end
  local function spells(qid) local p = {}; for _, s in ipairs(D.Teaches(qid)) do p[#p + 1] = s.name end return #p > 0 and table.concat(p, ", ") or nil end
  local taught = spells(id) or #chain > 1 and last ~= id and spells(last)
  if taught then lines[#lines + 1] = "|cff7fdc5a" .. L("Teaches: %s", taught) .. "|r" end
  if #own > 0 then lines[#lines + 1] = "|cffffd100" .. L["Rewards:"] .. "|r " .. names(own) end
  if #fin > 0 then
    local lq = D:Quest(last)
    lines[#lines + 1] = "|cffffd100" .. (iconsOnly and L["Chain ends with:"] or L("Chain ends with %s:", "|r" .. ((lq and lq[1]) or L["Quest "] .. last))) .. "|r " .. names(fin)
  end
  for _, fl in ipairs(QS.FlagLines(id)) do lines[#lines + 1] = "|cffc0c0c0" .. fl .. "|r" end
  if QS.Learning(id) then lines[#lines + 1] = "|cff7fbfff" .. L["ForeverDB is still learning this quest - doing it fills in what's missing"] .. "|r" end
  if footer then lines[#lines + 1] = footer end
  if #own > 0 or #fin > 0 then lines[#lines + 1] = "|cff808080" .. L["Hold Alt to look at the reward items"] .. "|r" end
  QS:TipExtra(id, lines, false, true)      -- the quest ID last
  lines.hasId = true
  lines.items = (#own > 0 or #fin > 0) and { own = own, fin = fin, last = last } or nil
  -- (QS.tipItems, for Alt: set by whoever shows the lines - the map's pins only make them)
  return lines
end

-- (Cutting Teeth 788: "The New Horde" 787 or "Your Place in the World" 4641 only send you to Gornek, he gives it to anybody. ForeverDB takes 4641 out
-- of the two and leaves 787, given in Orgrimmar: a new orc or troll was led out of the Valley of Trials to Mulgore. Since December 30 it is 787 that names 788 as its next one: no need either)
local FREE = { [788] = true }
local questNPCs     -- (Quests.lua, reputation: the NPCs of the quests you could do)
function QS:BuildPool()
  QS.cache = {}
  questNPCs = nil
  -- quests that name another as their next one: that next quest needs one of them first, even
  -- where the data has no prerequisite (The Goblin Trader -> Smuggler's Paradise)
  QS.prevOf = {}
  for id, x in pairs(D.db.qx or {}) do
    if x[7] and x[6] ~= x[7] and not FREE[x[7]] then          -- (a breadcrumb's "next" is the quest it sends you to - never needed)
      local t = QS.prevOf[x[7]]
      if not t then t = {}; QS.prevOf[x[7]] = t end
      t[#t + 1] = id
    end
  end
  for _, t in pairs(QS.prevOf) do table.sort(t) end
  Q.char.blocked = Q.char.blocked or {}
  local pool = {}
  for id in pairs(D.db.quest) do
    if not Q.char.skipped[id] and QS:Info(id) then pool[#pool + 1] = id end
  end
  table.sort(pool)
  QS.pool = pool
  Q:Debug(#pool .. " quests possible for this character")
  return pool
end

-- ------------------------------------------------------------------ dynamic availability
-- `st` is a planning state: { done = set, log = set, level = n }. Without it the live state is used.
-- could this character ever take that quest (race / class / a quest giver of your faction)? An
-- "one of these first" prerequisite made only of quests you can never take isn't yours to do
-- (The Brassbolts Brothers is an Alliance breadcrumb for Gahz'rilla; Horde just take Gahz'rilla).
local everCache = {}
function QS.ResetEver() wipe(everCache) end
function QS:CanEverTake(id)
  local c = everCache[id]
  if c ~= nil and D.TwoWays(id) then c = nil end              -- (changes when you begin one of the two)
  if c ~= nil then return c end
  local q, p = D:Quest(id), Q.player
  local ok = q ~= nil and QS.Mine(id)
  if ok and not D.startItem[id] then
    local any = false
    for _, k in ipairs(D:Givers(id) or {}) do if giverOK(k, p.faction) then any = true; break end end
    ok = any
  end
  everCache[id] = ok
  return ok
end
-- does a quest count for "everything there is to do" (Complete.lua)? Whatever your settings leave out of the route: "zone", "class",
-- "dungeon" (with its area), or nil = repeatable, seasonal, a profession's you don't have, another side's, not in the game
function QS.Counts(id)
  if not QS:CanEverTake(id) then return nil end
  local done = QS.done and QS.done[id]
  if not done and (QS.Replaced(id) or D.Moved(id)) then return nil end
  local x = D:QuestExtra(id) or {}
  local fl = D.db.qflag and D.db.qflag[id]
  if x[13] and x[13] % 2 == 1 or type(fl) == "string" and fl:find("p", 1, true) or QS.RepTurnIn(id, x) then return nil end
  if Q.Events and Q.Events.Of(id) then return nil end
  local sort = x[11]
  -- (16941: the Craftsman's Writs, a new one every time)
  if x[14] and not QS.HasSkill(x[14]) or sort == 16941 then return nil end
  if #(D:Enders(id) or {}) == 0 then return nil end
  -- (a quest that only sends you to another one can't be had any more once you have that)
  if not done and type(x[6]) == "number" and x[6] > 0 then return nil end
  if type(sort) == "number" and sort < 0 then
    if CLASS_SORT[sort] then return CLASS_SORT[sort] == Q.player.class and "class" or nil end
    if SEASONAL_SORT[sort] or SKIP_SORT[sort] then return nil end
  elseif sort and (RAID[sort] or D.RAID_AREA[sort] or DUNGEON[sort] or D:Dungeon(sort)) then return "dungeon", sort end
  return "zone"
end
-- Quests started AND handed in at the same object (Locked Cabinet, Corrupted Songflower, Crystal
-- Pylons ...) that list items: those items open / use the object - you can't take the quest without
-- them (Locked Away needs the Dalson Cabinet Key). Returns the item list, else nil.
local keyCache = {}
function QS.KeyItems(id)
  local c = keyCache[id]
  if c ~= nil then return c or nil end
  keyCache[id] = false
  local x = D:QuestExtra(id)
  local g, e = D:Givers(id), D:Enders(id)
  if not (x and x[10] and #x[10] > 0 and g and e and #g > 0 and #g == #e) then return end
  for i, k in ipairs(g) do
    if not tostring(k):match("^o") or e[i] ~= k then return end
  end
  keyCache[id] = x[10]
  return x[10]
end
local function hasItem(it)
  local P = Q.Planner
  if P and P.bagSet then return P.bagSet[it] == true end
  local n = (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(it)) or (GetItemCount and GetItemCount(it)) or 0
  return n > 0
end
function QS.HasKeyItems(id)
  for _, it in ipairs(QS.KeyItems(id) or {}) do
    if not hasItem(it) then return false end
  end
  return true
end
-- item id -> true for every such item (the planner replans when one comes / goes)
local keyIndex
function QS.KeyItemIndex()
  if keyIndex then return keyIndex end
  keyIndex = {}
  for id in pairs(D.db and D.db.qg or {}) do
    for _, it in ipairs(QS.KeyItems(id) or {}) do keyIndex[it] = true end
  end
  return keyIndex
end

-- "one of these first", without this quest's own breadcrumbs: a breadcrumb only sends you to the quest giver and
-- is never needed (ForeverDB turns a breadcrumb's "next" link into a prerequisite - Wolves Across the Border 33
-- "needed" Eagan Peltskinner 5261, and with breadcrumbs skipped 153 quests could never be taken). nil = none left.
local realAny = {}
function QS.RealAny(id, x)
  if FREE[id] then return nil end
  local c = realAny[id]
  if c ~= nil then return c or nil end
  local out = {}
  for _, pre in ipairs(x[3] or {}) do
    local px = pre > 0 and D:QuestExtra(pre)
    if not (px and px[6] == id) then out[#out + 1] = pre end
  end
  if #out == 0 then out = false elseif #out == #x[3] then out = x[3] end
  realAny[id] = out
  return out or nil
end
-- (a negative prerequisite is the game's "must be in your quest log": The Completed Orb of Dar'Orahil 4964
-- needs -4962 = 4962 picked up and not handed in yet)
local function anyOf(list, done, log)
  local takeable = false
  for _, pre in ipairs(list) do
    if pre < 0 then
      if log and log[-pre] then return true end
      if QS:CanEverTake(-pre) then takeable = true end
    else
      if done[pre] then return true end
      if QS:CanEverTake(pre) then takeable = true end
    end
  end
  return not takeable          -- none of them is for you: not your requirement
end

-- ------------------------------------------------------------------ reputation / hostile quest NPCs
-- your standing with a faction: 1 hated .. 4 neutral .. 8 exalted (and the raw value), nil = not known
local standCache = {}
Q:On("UPDATE_FACTION", function() wipe(standCache) end)
function QS.Standing(faction)
  if not faction then return end
  local c = standCache[faction]
  if c then return c[1], c[2] end
  local r, v = QS.StandingNow(faction)
  standCache[faction] = { r, v }
  return r, v
end
function QS.StandingNow(faction)
  if C_Reputation and C_Reputation.GetFactionDataByID then
    local ok, d = pcall(C_Reputation.GetFactionDataByID, faction)
    if ok and type(d) == "table" and d.reaction and not Q.Secret(d.reaction) then return d.reaction, d.currentStanding end
  end
  if GetFactionInfoByID then
    local ok, name, _, standing, _, _, value = pcall(GetFactionInfoByID, faction)
    if ok and name and standing and not Q.Secret(standing) then return standing, value end
  end
end
-- quest NPCs seen hostile / unfriendly to this character (UnitReaction <= 3): they won't talk to you,
-- and their camp attacks you. Cleared when seen friendly again (your reputation went up)
-- the NPCs that give or take quests you could do (only those are worth remembering; rebuilt with the pool)
local function isQuestNPC(npc)
  if not questNPCs then
    questNPCs = {}
    for _, id in ipairs(QS.pool or {}) do
      local info = QS:Info(id)
      for _, list in ipairs({ info and info.givers or {}, info and info.enders or {} }) do
        for _, k in ipairs(list) do
          local n = tonumber(tostring(k):match("^c:?(%d+)$"))
          if n then questNPCs[n] = true end
        end
      end
    end
    for id in pairs(QS.log or {}) do
      local info = QS:Info(id)
      for _, k in ipairs(info and info.enders or {}) do
        local n = tonumber(tostring(k):match("^c:?(%d+)$"))
        if n then questNPCs[n] = true end
      end
    end
  end
  return questNPCs[npc]
end
QS.IsQuestNPC = isQuestNPC
Q:On("QC_QUESTS_CHANGED", function() questNPCs = nil end)
-- (earlier versions remembered every hostile mob: keep only quest NPCs)
Q:On("QC_READY", function()
  Q.After(5, function()
    local h = Q.char and Q.char.hostile
    if type(h) ~= "table" then return end
    for npc in pairs(h) do if not isQuestNPC(npc) then h[npc] = nil end end
  end)
end)
function QS.NoteReaction(unit)
  if not (UnitExists and UnitExists(unit)) or (UnitIsPlayer and UnitIsPlayer(unit)) then return end
  local k = Q.UnitKey(unit)
  local npc = k and tonumber(k:match("^c(%d+)$"))
  if not npc or not UnitReaction or not isQuestNPC(npc) then return end
  local ok, r = pcall(UnitReaction, unit, "player")
  if not ok or not r or Q.Secret(r) then return end
  Q.char.hostile = type(Q.char.hostile) == "table" and Q.char.hostile or {}
  local was = Q.char.hostile[npc]
  if r <= 3 then Q.char.hostile[npc] = time() elseif was then Q.char.hostile[npc] = nil end
  if (r <= 3) ~= (was ~= nil) and Q.Planner then Q.Planner:Replan(2) end
end
for _, ev in ipairs({ "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT" }) do
  Q:On(ev, function() pcall(QS.NoteReaction, ev == "PLAYER_TARGET_CHANGED" and "target" or "mouseover") end)
end
Q:On("NAME_PLATE_UNIT_ADDED", function(unit) if type(unit) == "string" and not Q.Secret(unit) then pcall(QS.NoteReaction, unit) end end)

-- why you can't deal with this quest's NPCs, or nil: keys = info.givers / info.enders
function QS.RepBlock(id, keys)
  local info = QS:Info(id)
  if not info then return end
  local x = info.x or {}
  -- the reputation the quest needs (ForeverDB x[19] = {faction, minimum value})
  local need = x[19]
  if type(need) == "table" and need[1] then
    local reaction, value = QS.Standing(need[1])
    if value and need[2] and value < need[2] then return L["needs more reputation"] end
    if not reaction and (need[2] or 0) > 0 then return L["needs reputation you don't have yet"] end
  end
  -- the faction the quest gives reputation with is the quest NPCs' own: hostile / unfriendly with it,
  -- they won't talk to you (Timbermaw, Bloodsail, Wildhammer ... before you've earned them)
  local rep = x[15]
  if type(rep) == "table" and rep[1] and (rep[2] or 0) > 0 then
    local reaction = QS.Standing(rep[1])
    if reaction and reaction <= 3 then return L["hostile with its faction"] end
  end
  -- its NPCs were seen hostile to you
  local h = Q.char and Q.char.hostile
  if h and keys and #keys > 0 then
    local all = true
    for _, k in ipairs(keys) do
      local npc = tonumber(tostring(k):match("^c:?(%d+)$"))
      if not (npc and h[npc]) then all = false break end
    end
    if all then return L["its NPC is hostile to you"] end
  end
end

-- the item a quest starts with is in your bags or bank
local function gotStart(id)
  local it = D.startItem and D.startItem[id]
  if not (it and C_Item and C_Item.GetItemCount) then return false end
  local ok, n = pcall(C_Item.GetItemCount, it, true)
  return ok and type(n) == "number" and not Q.Secret(n) and n > 0
end
-- how far the nearest one who gives a quest is from you (another continent: very; nobody knows: the most)
function QS.GiverFar(id)
  local me, best = D:PlayerPos(), 1e9
  local i = QS:Info(id)
  for _, k in ipairs(me and i and i.givers or {}) do
    local p = D.Nearest(me, D:Points(k))
    local d = p and (p.i == me.i and D.Dist(me, p) or 1e6)
    if d and d < best then best = d end
  end
  return best
end
-- of quests of which one is enough, the one to do. Class quests are given in several cities: of those you can take now the nearest
-- (an undead warrior starts with Dillinger in Brill, not in the Barrens). Else the first one you can ever do; nil: none
function QS.OneOf(l)
  local first, best, far
  for _, q in ipairs(l) do
    q = math.abs(q)
    local i = QS:Info(q)
    if i then
      first = first or q
      if i.class and #l > 1 and QS:Available(q) then
        local d = QS.GiverFar(q)
        if not best or d < far then best, far = q, d end
      end
    end
  end
  return best or first
end
-- the quests that only point the way to one: { ids } or nil
local leads, leadsOf
function QS.LeadsTo(id)
  if not leads or leadsOf ~= D.db.qx then
    leads, leadsOf = {}, D.db.qx
    for q, x in pairs(D.db.qx or {}) do
      if x[6] then leads[x[6]] = leads[x[6]] or {}; table.insert(leads[x[6]], q) end
    end
  end
  return leads[id]
end
QS.offers = {}
function QS:Available(id, st)
  local info = QS:Info(id)
  if not info then return false end
  -- secrets: what they need first (the torch before the Ancient Hilt ...)
  if info.secret and Q.Secrets.Gate and not Q.Secrets.Gate(id, st) then return false end
  local done = st and st.done or QS.done
  local log = st and st.log or QS.log
  local level = st and st.level or Q.player.level
  if done[id] or log[id] then return false end
  if level < info.min then return false end
  for _, q in ipairs(info.opens or {}) do
    -- (it's yours, or begun, or the book that starts it is in your bags; or you did the other quest that gives the book)
    if done[q] or log[q] or gotStart(q) then return false end
    for _, o in ipairs((D:QuestExtra(q) or {})[3] or {}) do o = math.abs(o); if o ~= id and QS.Opens(o) and (done[o] or log[o]) then return false end end
  end
  if QS.RepBlock(id, info.givers) then return false end
  -- needs an item to open / use its object (a key): not before it's in your bags
  if not log[id] and not QS.HasKeyItems(id) then return false end
  -- the quest giver didn't offer it when you stood there: not available yet (cleared on level up /
  -- turn-ins, which can unlock it). Only for the live state, not for planning ahead.
  if not st and Q.char.blocked and Q.char.blocked[id] then return false end
  if st and st.blocked and st.blocked[id] then return false end
  local x = info.x
  -- (its giver offered it to you: it is there, whatever the database says it needs)
  local here = QS.offers[id]
  -- other players' recordings: every one of its givers didn't offer it at this level or higher (ForeverDB qmiss), so it needs something the
  -- database doesn't know yet. Not for a quest with others before it: what it needs is known, and those recordings were made in the moment the one
  -- before it was handed in (Rattling the Rattlecages, Sting of the Scorpid: they kept every new undead, orc and tauren from their first quests)
  local miss = D.db and D.db.qmiss and D.db.qmiss[id]
  if miss and not here and not x[3] and not x[4] and info.givers and #info.givers > 0 then
    local all = true
    for _, k in ipairs(info.givers) do
      local npc = tonumber(tostring(k):match("^c:?(%d+)$"))
      if not (npc and miss[npc] and level <= miss[npc]) then all = false break end
    end
    -- (one that only leads to it is what was missing: The Mindless Ones after Rude Awakening)
    if all then
      local lead = QS.LeadsTo(id) or QS.prevOf and QS.prevOf[id]
      if not lead or not anyOf(lead, done) then return false end
    end
  end
  -- ("next in the chain" alone is no reason to wait: ForeverDB names what a quest really needs since 2026.12.28.355. Cutting Teeth, their request R-17)
  if x[3] and not here then
    local any = QS.RealAny(id, x)
    if any and not anyOf(any, done, log) then
      -- (a repeatable quest that gives a book: the game may not list it as done - the book in your bags says it is)
      local gave = false
      for _, pre in ipairs(any) do if QS.Opens(math.abs(pre)) then gave = true end end
      if not (gave and gotStart(id)) then return false end
    end
  end
  if x[4] and not here then
    for _, pre in ipairs(x[4]) do
      if pre < 0 then if not log[-pre] then return false end
      elseif not done[pre] then return false end
    end
  end
  if x[5] then
    for _, ex in ipairs(x[5]) do if done[ex] or log[ex] then return false end end
  end
  if info.breadcrumbFor and (done[info.breadcrumbFor] or log[info.breadcrumbFor]) then return false end
  if x[19] then
    local value
    if C_Reputation and C_Reputation.GetFactionDataByID then
      local fd = C_Reputation.GetFactionDataByID(x[19][1])
      value = fd and fd.currentStanding
    elseif GetFactionInfoByID then
      value = select(6, GetFactionInfoByID(x[19][1]))
    end
    if value and value < x[19][2] then return false end
  end
  return true
end

-- ------------------------------------------------------------------ events
-- QUEST_LOG_UPDATE fires all the time (kills, loot, other players' quests nearby...). Only tell
-- the rest of Questicus when the log really changed - a quest added / removed / completed / failed
-- or an objective moved - otherwise the route was rebuilt every few seconds for nothing (lag).
local function sameObjectives(a, b)
  if #a ~= #b then return false end
  for i = 1, #a do
    local x, y = a[i], b[i]
    if x.finished ~= y.finished or x.numFulfilled ~= y.numFulfilled or x.text ~= y.text then return false end
  end
  return true
end
local function sameLog(old, new)
  if not old then return false end
  for id, e in pairs(new) do
    local o = old[id]
    if not o or o.complete ~= e.complete or o.failed ~= e.failed or o.index ~= e.index
      or not sameObjectives(o.objectives or {}, e.objectives or {}) then return false end
  end
  for id in pairs(old) do if not new[id] then return false end end
  return true
end
local function changed(force)
  local old = QS.log
  QS:ReadLog()
  if not force and sameLog(old, QS.log) then return end
  QS.LookWays()
  Q:Send("QC_QUESTS_CHANGED")
end
local function changedNow() changed(true) end
Q:On("QC_READY", function(ok)
  if not ok then return end
  QS:ReadDone()
  QS:ReadLog()
  QS:BuildPool()
  QS.LookWays()
end)
Q:On("QUEST_LOG_UPDATE", function() Q.Throttle("log", 0.3, changed) end)
-- a quest taken (again) or dropped: forget what was worked out about it while it was in the log in
-- another state (its spots, "the game's waypoint" for a finished one ...), so abandoning and taking it
-- again is planned from what the log says now
local ways
function QS.LookWays()
  local k = D.WaysKey()
  if ways == nil or not QS.pool then ways = k return end
  if k == ways then return end
  ways = k
  QS:BuildPool()
  if Q.Planner and Q.Planner.BuildAsync then Q.Planner:BuildAsync() end
end
local function fresh(id)
  if type(id) ~= "number" or id < 1 then return end
  -- (one of two chains begun or given up: the other one goes or comes back)
  if D.TwoWays(id) then Q.After(0.5, QS.LookWays) end
  everCache[id] = nil
  QS.cache[id] = nil       -- (a quest kept out - replaced / moved chain - that the game gave you after all)
  if Q.Planner and Q.Planner.ForgetMeta then Q.Planner.ForgetMeta(id) end
  if Q.char and Q.char.blocked then Q.char.blocked[id] = nil end
end
Q:On("QUEST_ACCEPTED", function(a, b)
  local id = b or a
  fresh(id)
  if type(id) == "number" then QS.done[id] = nil end     -- (in your log: not handed in)
  Q.Throttle("log", 0.1, changed)
  Q.After(1.5, function() Q.Throttle("log", 0.1, changed) end)
end)
Q:On("QUEST_REMOVED", function(id)
  fresh(id)
  Q.Throttle("log", 0.3, changed)
end)
-- a quest the NPC didn't offer stays off the route until something could have unlocked it: a level
-- up, or handing in a quest at that same NPC (the usual chain). Handing in anything anywhere used to
-- bring them all back (Remote Contact / Betrayed kept reappearing).
Q:On("QUEST_TURNED_IN", function(id)
  if id then QS.done[id] = true end
  -- counted, so the route moves on even when the log looks the same: quests taken and handed in at
  -- once (Mrs. Dalson's Diary, Locked Away ...) never show up in the quest log
  QS.turnins = (QS.turnins or 0) + 1
  local bl = Q.char and Q.char.blocked
  local done = id and QS:Info(id)
  if bl and next(bl) and done then
    local at = {}
    for _, k in ipairs(done.enders or {}) do at[k] = true end
    for _, k in ipairs(done.givers or {}) do at[k] = true end
    for bid in pairs(bl) do
      local bi = QS:Info(bid)
      for _, k in ipairs(bi and bi.givers or {}) do if at[k] then bl[bid] = nil; break end end
    end
  end
  Q.Throttle("turnin", 0.2, changedNow)
end)
Q:On("PLAYER_LEVEL_UP", function() if Q.char and Q.char.blocked then wipe(Q.char.blocked) end end)

-- the NPC in front of you doesn't offer a quest the route expected from it: remember that, replan,
-- and record it for the database (QuesticusCollect.qna)
-- a list of offers can be a moment old: is this one yours already, or did you just hand in the one before it?
local lastIn, lastInAt
function QS.Moving(id)
  if C_QuestLog and C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(id) then return true end
  if not lastIn or GetTime() - lastInAt > 3 then return false end
  local x = D:QuestExtra(id) or {}
  for _, l in ipairs({ x[3] or {}, x[4] or {}, QS.prevOf and QS.prevOf[id] or {}, QS.LeadsTo(id) or {} }) do
    for _, q in ipairs(l) do if q == lastIn then return true end end
  end
  return false
end
Q:On("QUEST_TURNED_IN", function(id) if type(id) == "number" and not Q.Secret(id) then lastIn, lastInAt = id, GetTime() end end)
function QS:NotOffered(npcKey, offered)
  if not npcKey then return end
  local P = Q.Planner
  local changed = false
  for id in pairs(offered) do
    local held = Q.char.blocked and Q.char.blocked[id]
    if type(id) == "number" and (held or not QS.offers[id]) then
      local was = QS:Available(id)
      QS.offers[id] = true
      if held then Q.char.blocked[id] = nil end
      if not was and QS:Available(id) then changed = true end
    end
  end
  local list = {}
  for _, s in ipairs(P.steps or {}) do
    list[#list + 1] = s
    for _, part in ipairs(s.inside or {}) do list[#list + 1] = part.step end   -- (a dungeon run's pick-ups inside)
  end
  for _, s in ipairs(list) do
    local id = s.quests and s.quests[1]
    -- only quests that should be open right now (later steps may wait for quests you haven't done yet)
    if s.type == "accept" and id and s.point and s.point.key == npcKey and not offered[id] and not QS.log[id]
      and not QS.Moving(id) and QS:Available(id) then
      QS.offers[id] = nil
      Q.char.blocked[id] = Q.player.level
      changed = true
      if QuesticusCollect and Q.db.collect ~= false then
        QuesticusCollect.qna = QuesticusCollect.qna or {}
        QuesticusCollect.qna[id] = { npc = npcKey, lv = Q.player.level, n = ((QuesticusCollect.qna[id] or {}).n or 0) + 1 }
      end
      Q:Print((L["%s isn't offered here yet - it probably needs a higher level or an earlier quest first. Route updated."])
        :format(s.title or ("quest " .. id)))
    end
  end
  if changed then P:Replan(0.2) end
end

Q:On("UNIT_QUEST_LOG_CHANGED", function(unit) if unit == "player" then Q.Throttle("log", 0.3, changed) end end)


-- ------------------------------------------------------------------ reward items (hold Alt on a quest tooltip)
-- Holding Alt while a quest tooltip is up opens a strip of the reward items (this quest's and the
-- ones its chain ends with) beside it; it stays while Alt is held or the mouse is on it, and each
-- item shows its own tooltip, so you can compare them.
do
  local T = Q.T
  local panel, itemTip
  local function build()
    panel = CreateFrame("Frame", "QuesticusRewardItems", UIParent)
    panel:SetFrameStrata("TOOLTIP")
    panel:EnableMouse(true)
    T.RFill(panel, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.97 }, 6)
    T.Border(panel, T.c.line, 6)
    panel.rows = {}
    panel.icons = {}
    itemTip = CreateFrame("GameTooltip", "QuesticusRewardItemTip", UIParent, "GameTooltipTemplate")
    itemTip:SetFrameStrata("TOOLTIP")
    panel:Hide()
  end
  local function icon(i)
    local b = panel.icons[i]
    if b then return b end
    b = CreateFrame("Button", nil, panel)
    b:SetSize(30, 30)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetAllPoints()
    b:SetScript("OnEnter", function(self)
      itemTip:SetOwner(self, "ANCHOR_RIGHT")
      itemTip:SetHyperlink("item:" .. self.item)
      itemTip:Show()
    end)
    b:SetScript("OnLeave", function() itemTip:Hide() end)
    b:SetScript("OnClick", function(self)
      if IsModifiedClick and IsModifiedClick("CHATLINK") then
        local _, link = Q.GetItemInfo(self.item)
        if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
      elseif IsModifiedClick and IsModifiedClick("DRESSUP") then
        local _, link = Q.GetItemInfo(self.item)
        if link and DressUpItemLink then DressUpItemLink(link) end
      end
    end)
    panel.icons[i] = b
    return b
  end
  local function label(i)
    local l = panel.rows[i]
    if not l then l = T.Text(panel, 11, T.c.gold); panel.rows[i] = l end
    return l
  end
  local function show()
    local info = QS.tipItems
    if not info then return end
    if not panel then build() end
    local y, n, li = -8, 0, 0
    local w = 160
    local function group(title, list)
      if #list == 0 then return end
      li = li + 1
      local l = label(li)
      l:ClearAllPoints(); l:SetPoint("TOPLEFT", 8, y); l:SetText(title); l:Show()
      w = math.max(w, (l:GetStringWidth() or 100) + 16)
      y = y - 16
      for k, it in ipairs(list) do
        n = n + 1
        local b = icon(n)
        b.item = it
        b.tex:SetTexture((C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(it)) or (GetItemIcon and GetItemIcon(it)) or 134400)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 8 + ((k - 1) % 6) * 34, y - math.floor((k - 1) / 6) * 34)
        b:Show()
      end
      y = y - math.ceil(#list / 6) * 34 - 4
      w = math.max(w, 16 + math.min(#list, 6) * 34)
    end
    group("Rewards", info.own)
    local lq = D:Quest(info.last)
    group(L("Chain ends with %s", (lq and lq[1]) or L["the last quest"]), info.fin)
    for i = n + 1, #panel.icons do panel.icons[i]:Hide() end
    for i = li + 1, #panel.rows do panel.rows[i]:Hide() end
    if n == 0 then return end
    panel:SetSize(w, -y + 4)
    -- (pinned where the tooltip is now: it stays put when the tooltip goes as you move onto it)
    local s = (GameTooltip.GetEffectiveScale and (GameTooltip:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)) or 1
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (GameTooltip:GetLeft() or 0) * s, ((GameTooltip:GetBottom() or 0) * s) - 2)
    panel:Show()
  end
  -- the quest a tooltip was built for is forgotten when that tooltip closes (unless the strip is up)
  GameTooltip:HookScript("OnHide", function()
    if not (panel and panel:IsShown()) then QS.tipItems = nil end
  end)
  local watch = Q.Worker()
  local wasAlt = false
  watch:SetScript("OnUpdate", function()
    local alt = IsAltKeyDown and IsAltKeyDown()
    if alt and not wasAlt and QS.tipItems and GameTooltip:IsShown() then show() end
    wasAlt = alt
    if panel and panel:IsShown() and not alt and not panel:IsMouseOver() then
      panel:Hide(); itemTip:Hide()
      if not GameTooltip:IsShown() then QS.tipItems = nil end
    end
  end)
end
